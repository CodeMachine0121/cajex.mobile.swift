import Foundation
import Observation
import CajexDomain
import CajexApplication

/// Drives the multi-server connection lifecycle: active server tracking, one-tap server switching,
/// explicit disconnect vs unpair/remove, embedded Tailscale node status, background/network reconnect,
/// and high-risk Daemon shutdown.
@MainActor
@Observable
public final class ConnectionViewModel {
    public private(set) var status: ConnectionStatusVo = .unpaired(endpoint: "", notice: nil)
    public private(set) var tailscaleStatus: TailscaleNodeStatusVo = .stopped
    public private(set) var connections: [SavedConnectionDto] = []
    public private(set) var lastEndpoint: String = ""
    public private(set) var reconnectEpoch: Int = 0
    public private(set) var isBusy: Bool = false
    public private(set) var errorMessage: String?
    public private(set) var noticeMessage: String?
    public private(set) var lastNetworkSummary: String = "監聽中"

    public let defaultDeviceName: String

    private let connectionUseCase: ConnectionUseCase
    private let workspaceUseCase: ProjectWorkspaceUseCase
    private let tailscaleNodeUseCase: TailscaleNodeUseCase
    private let networkPathMonitor: any INetworkPathMonitor
    private var networkTask: Task<Void, Never>?
    private var tailscaleTask: Task<Void, Never>?
    private var connectionOperationEpoch: UInt64 = 0
    private var cancelActiveOperation: (() -> Void)?

    public init(
        connectionUseCase: ConnectionUseCase,
        workspaceUseCase: ProjectWorkspaceUseCase,
        tailscaleNodeUseCase: TailscaleNodeUseCase,
        networkPathMonitor: any INetworkPathMonitor,
        defaultDeviceName: String = "My iPhone"
    ) {
        self.connectionUseCase = connectionUseCase
        self.workspaceUseCase = workspaceUseCase
        self.tailscaleNodeUseCase = tailscaleNodeUseCase
        self.networkPathMonitor = networkPathMonitor
        self.defaultDeviceName = defaultDeviceName
    }

    public var activeConnection: SavedConnectionDto? {
        connections.first(where: \.isActive)
    }

    public var otherConnections: [SavedConnectionDto] {
        connections.filter { !$0.isActive }
    }

    public var daemonVersion: String? {
        if case .connectedAuthenticated(_, _, let version) = status, !version.isEmpty {
            return version
        }
        return nil
    }

    public var connectedDeviceName: String? {
        if case .connectedAuthenticated(_, let deviceName, _) = status, !deviceName.isEmpty {
            return deviceName
        }
        return activeConnection?.deviceName
    }

    public func startMonitoringAndConnect() async {
        startTailscaleObserverIfNeeded()
        startNetworkObserverIfNeeded()
        await reloadConnections()
        await refreshConnection(markReconnecting: false, reason: nil)
    }

    /// Invoked when the scene moves to the background, so the return can tell how long the app was away.
    public func handleEnteredBackground() async {
        await connectionUseCase.recordEnteredBackground()
    }

    /// Invoked when the scene becomes active again after being in the background. The UseCase rebuilds the embedded
    /// Tailscale node if iOS may have reclaimed its sockets, then reconnects; an explicit user disconnect is kept.
    public func handleReturnToForeground(detail: String) async {
        await performRefreshConnection(
            markReconnecting: !status.isDisconnected,
            reason: detail,
            respectManualDisconnect: true,
            preserveErrorMessage: false,
            isResumingAfterBackground: true
        )
    }

    /// Invoked whenever the network path switches between Wi-Fi / 4G / 5G or comes back online.
    /// Respects an explicit user disconnect so the app does not reconnect behind the user's back.
    public func handleForegroundOrNetworkResume(detail: String) async {
        guard !status.isDisconnected else { return }
        await refreshConnection(markReconnecting: true, reason: detail, respectManualDisconnect: true)
    }

    public func refreshConnection(
        markReconnecting: Bool,
        reason: String?,
        respectManualDisconnect: Bool = false
    ) async {
        await performRefreshConnection(
            markReconnecting: markReconnecting,
            reason: reason,
            respectManualDisconnect: respectManualDisconnect,
            preserveErrorMessage: false
        )
    }

    public func reloadConnections() async {
        do {
            let snapshot = try await connectionUseCase.savedConnections()
            connections = snapshot.connections
            lastEndpoint = snapshot.lastEndpoint
        } catch is CancellationError {
            return
        } catch let domainError as DomainError {
            errorMessage = domainError.userMessage
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Called by the add-connection flow once the Daemon issued credentials and they were stored in Keychain.
    public func handlePaired(status pairedStatus: ConnectionStatusVo) async {
        let epoch = beginConnectionOperation()
        isBusy = false
        status = pairedStatus
        noticeMessage = nil
        errorMessage = nil
        await reloadConnections()
        guard connectionOperationEpoch == epoch else { return }
        reconnectEpoch &+= 1
    }

    /// Switches to another saved Daemon Server and connects immediately.
    /// Returns `true` when the newly selected server is authenticated and ready for workspace entry.
    @discardableResult
    public func selectServer(connectionId: String) async -> Bool {
        let epoch = beginConnectionOperation()
        let target = connections.first(where: { $0.connectionId == connectionId })
        if let target {
            status = .reconnecting(endpoint: target.endpoint, detail: "正在切換並連線至 \(target.host)...")
        }
        isBusy = true
        errorMessage = nil
        noticeMessage = nil

        let useCase = connectionUseCase
        let task = Task<Bool, Never> { [weak self] in
            do {
                let nextStatus = try await useCase.selectServer(connectionId: connectionId)
                guard let self, self.connectionOperationEpoch == epoch, !Task.isCancelled else { return false }
                self.status = nextStatus
                await self.reloadConnections()
                guard self.connectionOperationEpoch == epoch, !Task.isCancelled else { return false }
                self.isBusy = false
                self.cancelActiveOperation = nil
                if nextStatus.isAuthenticated {
                    self.reconnectEpoch &+= 1
                    return true
                }
                return false
            } catch is CancellationError {
                if let self, self.connectionOperationEpoch == epoch {
                    self.isBusy = false
                    self.cancelActiveOperation = nil
                }
                return false
            } catch let domainError as DomainError {
                guard let self, self.connectionOperationEpoch == epoch else { return false }
                self.errorMessage = domainError.userMessage
                self.isBusy = false
                self.cancelActiveOperation = nil
                return false
            } catch {
                guard let self, self.connectionOperationEpoch == epoch else { return false }
                self.errorMessage = error.localizedDescription
                self.isBusy = false
                self.cancelActiveOperation = nil
                return false
            }
        }
        cancelActiveOperation = { task.cancel() }
        return await task.value
    }

    public func activate(connectionId: String) async {
        _ = await selectServer(connectionId: connectionId)
    }

    /// Explicitly disconnects the active session while preserving the server and Keychain credentials.
    public func disconnect() async {
        let epoch = beginConnectionOperation()
        isBusy = true
        errorMessage = nil
        defer {
            if connectionOperationEpoch == epoch {
                isBusy = false
            }
        }

        let disconnectedStatus = await connectionUseCase.disconnect()
        guard connectionOperationEpoch == epoch else { return }
        status = disconnectedStatus
        noticeMessage = "已中斷與 Daemon Server 的連線，憑證仍保留，可隨時重新連線。"
        reconnectEpoch &+= 1
    }

    /// Reconnects the active saved server after an explicit disconnect or transient outage.
    @discardableResult
    public func reconnect() async -> Bool {
        let epoch = beginConnectionOperation()
        let activeEndpoint = currentKnownEndpoint()
        if !activeEndpoint.isEmpty {
            status = .reconnecting(endpoint: activeEndpoint, detail: "正在重新連線至 Daemon Server...")
        }
        isBusy = true
        errorMessage = nil
        noticeMessage = nil

        let useCase = connectionUseCase
        let preferredEndpoint = lastEndpoint
        let task = Task<Bool, Never> { [weak self] in
            let nextStatus = await useCase.reconnect(preferredEndpointRaw: preferredEndpoint)
            guard let self, self.connectionOperationEpoch == epoch, !Task.isCancelled else { return false }
            self.status = nextStatus
            await self.reloadConnections()
            guard self.connectionOperationEpoch == epoch, !Task.isCancelled else { return false }
            self.isBusy = false
            self.cancelActiveOperation = nil
            if nextStatus.isAuthenticated {
                self.reconnectEpoch &+= 1
                return true
            }
            return false
        }
        cancelActiveOperation = { task.cancel() }
        return await task.value
    }

    /// Unpairs and removes a saved Daemon Server (best-effort remote revoke + local Keychain deletion).
    public func delete(connectionId: String) async {
        let epoch = beginConnectionOperation()
        let deletingActive = activeConnection?.connectionId == connectionId
        isBusy = true
        errorMessage = nil
        noticeMessage = nil
        var deleteError: String?

        do {
            let result = try await connectionUseCase.deleteConnection(connectionId: connectionId)
            guard connectionOperationEpoch == epoch else { return }
            if let failure = result.remoteFailureMessage {
                noticeMessage = "已移除本機主機與憑證，但遠端撤銷未完成：\(failure)"
            } else {
                noticeMessage = "已在主機端撤銷此裝置，並清除本機 Keychain 憑證。"
            }
        } catch is CancellationError {
            if connectionOperationEpoch == epoch {
                isBusy = false
            }
            return
        } catch let domainError as DomainError {
            deleteError = domainError.userMessage
        } catch {
            deleteError = error.localizedDescription
        }

        guard connectionOperationEpoch == epoch else { return }
        if let deleteError {
            errorMessage = deleteError
        }
        isBusy = false
        await performRefreshConnection(
            markReconnecting: false,
            reason: nil,
            respectManualDisconnect: !deletingActive,
            preserveErrorMessage: deleteError != nil
        )
    }

    public func stopRemoteDaemon() async {
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }

        do {
            _ = try await workspaceUseCase.stopDaemon()
            status = .tailscaleUnavailable(reason: "已向遠端 Cajex Daemon 送出停止請求")
            noticeMessage = "已送出停止遠端 Daemon 指令。"
            reconnectEpoch &+= 1
        } catch is CancellationError {
            return
        } catch let domainError as DomainError {
            errorMessage = domainError.userMessage
            if case .unauthenticated = domainError {
                await refreshConnection(markReconnecting: false, reason: nil)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func reportTailscaleLoginFailure(_ message: String) {
        errorMessage = message
    }

    public func clearFeedback() {
        errorMessage = nil
        noticeMessage = nil
    }

    public func handleAuthorizationFailureIfNeeded(_ error: Error) async {
        if case DomainError.unauthenticated = error {
            await refreshConnection(markReconnecting: false, reason: nil)
        }
    }

    private func startTailscaleObserverIfNeeded() {
        guard tailscaleTask == nil else { return }
        let stream = tailscaleNodeUseCase.statusUpdates()
        tailscaleTask = Task { [weak self] in
            for await nodeStatus in stream {
                guard let self else { break }
                let becameRunning = nodeStatus.isRunning && !self.tailscaleStatus.isRunning
                self.tailscaleStatus = nodeStatus
                if becameRunning && !self.status.isDisconnected {
                    await self.refreshConnection(markReconnecting: false, reason: nil, respectManualDisconnect: true)
                }
            }
        }
    }

    private func startNetworkObserverIfNeeded() {
        guard networkTask == nil else { return }
        let stream = networkPathMonitor.pathUpdates()
        networkTask = Task { [weak self] in
            var previousInterface: String?
            var wasSatisfied: Bool?
            for await snapshot in stream {
                guard let self else { break }
                self.lastNetworkSummary = snapshot.isSatisfied ? snapshot.interfaceSummary : "無網路連線"
                let switched = (previousInterface != nil && previousInterface != snapshot.interfaceSummary)
                let recovered = (wasSatisfied == false && snapshot.isSatisfied)
                previousInterface = snapshot.interfaceSummary
                wasSatisfied = snapshot.isSatisfied

                if !snapshot.isSatisfied {
                    if self.status.isAuthenticated {
                        self.status = .reconnecting(
                            endpoint: self.currentKnownEndpoint(),
                            detail: "行動網路中斷，等待網路恢復..."
                        )
                    }
                } else if switched || recovered {
                    await self.handleForegroundOrNetworkResume(
                        detail: "偵測到網路切換至 \(snapshot.interfaceSummary)，正在重建連線與串流..."
                    )
                }
            }
        }
    }

    private func beginConnectionOperation() -> UInt64 {
        cancelActiveOperation?()
        cancelActiveOperation = nil
        connectionOperationEpoch &+= 1
        return connectionOperationEpoch
    }

    private func performRefreshConnection(
        markReconnecting: Bool,
        reason: String?,
        respectManualDisconnect: Bool,
        preserveErrorMessage: Bool,
        isResumingAfterBackground: Bool = false
    ) async {
        let epoch = beginConnectionOperation()
        let activeEndpoint = currentKnownEndpoint()
        if markReconnecting, !activeEndpoint.isEmpty {
            status = .reconnecting(endpoint: activeEndpoint, detail: reason ?? "正在重新連線並同步最新狀態...")
        }
        isBusy = true
        if !preserveErrorMessage {
            errorMessage = nil
        }

        let useCase = connectionUseCase
        let preferredEndpoint = lastEndpoint
        let task = Task<Void, Never> { [weak self] in
            let nextStatus = isResumingAfterBackground
                ? await useCase.resumeAfterBackground(preferredEndpointRaw: preferredEndpoint)
                : await useCase.evaluateConnection(
                    preferredEndpointRaw: preferredEndpoint,
                    respectManualDisconnect: respectManualDisconnect
                )
            guard let self, self.connectionOperationEpoch == epoch, !Task.isCancelled else { return }
            self.status = nextStatus
            await self.reloadConnections()
            guard self.connectionOperationEpoch == epoch, !Task.isCancelled else { return }
            self.isBusy = false
            self.cancelActiveOperation = nil
            if nextStatus.isAuthenticated {
                self.reconnectEpoch &+= 1
            }
        }
        cancelActiveOperation = { task.cancel() }
        await task.value
    }

    private func currentKnownEndpoint() -> String {
        switch status {
        case .connectedAuthenticated(let endpoint, _, _),
             .unpaired(let endpoint, _),
             .reconnecting(let endpoint, _),
             .disconnected(let endpoint, _):
            return endpoint.isEmpty ? (activeConnection?.endpoint ?? lastEndpoint) : endpoint
        case .tailscaleUnavailable:
            return activeConnection?.endpoint ?? lastEndpoint
        }
    }
}
