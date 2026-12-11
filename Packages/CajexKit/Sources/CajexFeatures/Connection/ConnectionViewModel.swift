import Foundation
import Observation
import CajexDomain
import CajexApplication

/// Drives the four-state connection banner, the embedded Tailscale node status, the saved host connections
/// (switch / delete), background/network reconnect orchestration, and high-risk Daemon shutdown.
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

    public func startMonitoringAndConnect() async {
        startTailscaleObserverIfNeeded()
        startNetworkObserverIfNeeded()
        await reloadConnections()
        await refreshConnection(markReconnecting: false, reason: nil)
    }

    /// Invoked whenever iOS returns from background to foreground or switches between Wi-Fi / 4G / 5G.
    public func handleForegroundOrNetworkResume(detail: String) async {
        await refreshConnection(markReconnecting: true, reason: detail)
    }

    public func refreshConnection(markReconnecting: Bool, reason: String?) async {
        let activeEndpoint = currentKnownEndpoint()
        if markReconnecting, !activeEndpoint.isEmpty {
            status = .reconnecting(endpoint: activeEndpoint, detail: reason ?? "正在重新連線並同步最新狀態...")
        }
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }

        let nextStatus = await connectionUseCase.evaluateConnection(preferredEndpointRaw: lastEndpoint)
        status = nextStatus
        await reloadConnections()
        if nextStatus.isAuthenticated {
            reconnectEpoch &+= 1
        }
    }

    public func reloadConnections() async {
        do {
            let snapshot = try await connectionUseCase.savedConnections()
            connections = snapshot.connections
            lastEndpoint = snapshot.lastEndpoint
        } catch let domainError as DomainError {
            errorMessage = domainError.userMessage
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Called by the add-connection flow once the Daemon issued credentials and they were stored in Keychain.
    public func handlePaired(status pairedStatus: ConnectionStatusVo) async {
        status = pairedStatus
        noticeMessage = nil
        errorMessage = nil
        await reloadConnections()
        reconnectEpoch &+= 1
    }

    public func activate(connectionId: String) async {
        guard connections.first(where: { $0.connectionId == connectionId })?.isActive == false else { return }
        isBusy = true
        errorMessage = nil
        noticeMessage = nil
        do {
            try await connectionUseCase.activateConnection(connectionId: connectionId)
        } catch let domainError as DomainError {
            errorMessage = domainError.userMessage
        } catch {
            errorMessage = error.localizedDescription
        }
        isBusy = false
        await refreshConnection(markReconnecting: true, reason: "正在切換主機連線...")
    }

    public func delete(connectionId: String) async {
        isBusy = true
        errorMessage = nil
        noticeMessage = nil
        do {
            let result = try await connectionUseCase.deleteConnection(connectionId: connectionId)
            if let failure = result.remoteFailureMessage {
                noticeMessage = "已刪除本機連線，但主機端撤銷未完成：\(failure)"
            } else {
                noticeMessage = "已在主機端撤銷此裝置，並清除本機 Keychain 憑證。"
            }
        } catch let domainError as DomainError {
            errorMessage = domainError.userMessage
        } catch {
            errorMessage = error.localizedDescription
        }
        isBusy = false
        await refreshConnection(markReconnecting: false, reason: nil)
    }

    public func stopRemoteDaemon() async {
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }

        do {
            _ = try await workspaceUseCase.stopDaemon()
            status = .tailscaleUnavailable(reason: "已向本機 Daemon 送出停止請求")
        } catch let domainError as DomainError {
            errorMessage = domainError.userMessage
            if case .unauthenticated = domainError {
                await refreshConnection(markReconnecting: false, reason: nil)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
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
                if becameRunning {
                    await self.refreshConnection(markReconnecting: false, reason: nil)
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
                    await self.handleForegroundOrNetworkResume(detail: "偵測到網路切換至 \(snapshot.interfaceSummary)，正在重建連線與串流...")
                }
            }
        }
    }

    private func currentKnownEndpoint() -> String {
        switch status {
        case .connectedAuthenticated(let endpoint, _, _),
             .unpaired(let endpoint, _),
             .reconnecting(let endpoint, _):
            return endpoint.isEmpty ? lastEndpoint : endpoint
        case .tailscaleUnavailable:
            return lastEndpoint
        }
    }
}
