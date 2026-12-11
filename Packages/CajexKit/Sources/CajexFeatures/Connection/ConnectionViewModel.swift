import Foundation
import Observation
import CajexDomain
import CajexApplication

/// Drives the four-state connection banner, one-time QR/code pairing, background/network reconnect orchestration,
/// and remote device revocation cleanup.
@MainActor
@Observable
public final class ConnectionViewModel {
    public private(set) var status: ConnectionStatusVo = .unpaired(endpoint: "", notice: nil)
    public private(set) var reconnectEpoch: Int = 0
    public private(set) var isBusy: Bool = false
    public private(set) var errorMessage: String?
    public private(set) var lastNetworkSummary: String = "監聽中"

    public var endpointInput: String = ""
    public var pairingCodeInput: String = ""
    public var deviceNameInput: String = "My iPhone"

    private let connectionUseCase: ConnectionUseCase
    private let workspaceUseCase: ProjectWorkspaceUseCase
    private let networkPathProxy: any INetworkPathProxy
    private var networkTask: Task<Void, Never>?

    public init(
        connectionUseCase: ConnectionUseCase,
        workspaceUseCase: ProjectWorkspaceUseCase,
        networkPathProxy: any INetworkPathProxy,
        defaultDeviceName: String = "My iPhone"
    ) {
        self.connectionUseCase = connectionUseCase
        self.workspaceUseCase = workspaceUseCase
        self.networkPathProxy = networkPathProxy
        self.deviceNameInput = defaultDeviceName
    }

    public func startMonitoringAndConnect() async {
        if let saved = await connectionUseCase.savedEndpointAndDevice() {
            endpointInput = saved.endpoint
            deviceNameInput = saved.device.name
        }
        startNetworkObserverIfNeeded()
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

        let nextStatus = await connectionUseCase.evaluateConnection(preferredEndpointRaw: endpointInput)
        status = nextStatus
        if nextStatus.isAuthenticated {
            reconnectEpoch &+= 1
        }
    }

    public func pairManually() async {
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }

        do {
            status = try await connectionUseCase.pair(
                input: PairDeviceInputDto(
                    endpointRaw: endpointInput,
                    pairingCode: pairingCodeInput,
                    deviceName: deviceNameInput
                )
            )
            pairingCodeInput = ""
            reconnectEpoch &+= 1
        } catch let domainError as DomainError {
            errorMessage = domainError.userMessage
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func pairFromQRCode(_ qrURIString: String) async {
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }

        do {
            status = try await connectionUseCase.pair(qrURIString: qrURIString, deviceName: deviceNameInput)
            if let saved = await connectionUseCase.savedEndpointAndDevice() {
                endpointInput = saved.endpoint
            }
            pairingCodeInput = ""
            reconnectEpoch &+= 1
        } catch let domainError as DomainError {
            errorMessage = domainError.userMessage
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func unpair(revokeOnDaemon: Bool) async {
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }

        status = await connectionUseCase.unpairCurrentDevice(revokeOnDaemon: revokeOnDaemon)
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

    private func startNetworkObserverIfNeeded() {
        guard networkTask == nil else { return }
        let stream = networkPathProxy.pathUpdates()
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
            return endpoint.isEmpty ? endpointInput : endpoint
        case .tailscaleUnavailable:
            return endpointInput
        }
    }
}
