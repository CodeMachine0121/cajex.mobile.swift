import Foundation
import Observation
import CajexDomain
import CajexApplication

/// Drives the "新增連線" sheet: embedded Tailscale login state, Tailscale host address, 6-digit pairing code,
/// and QR (`cajex://pair?endpoint=...&code=...`) pairing.
@MainActor
@Observable
public final class AddConnectionViewModel {
    public var endpointInput: String
    public var pairingCodeInput: String = ""
    public var deviceNameInput: String

    public private(set) var isBusy: Bool = false
    public private(set) var errorMessage: String?
    public private(set) var didPair: Bool = false

    private let connectionUseCase: ConnectionUseCase
    private let connectionViewModel: ConnectionViewModel

    public init(connectionUseCase: ConnectionUseCase, connectionViewModel: ConnectionViewModel) {
        self.connectionUseCase = connectionUseCase
        self.connectionViewModel = connectionViewModel
        self.endpointInput = connectionViewModel.lastEndpoint
        self.deviceNameInput = connectionViewModel.defaultDeviceName
    }

    public var tailscaleStatus: TailscaleNodeStatusVo {
        connectionViewModel.tailscaleStatus
    }

    public var canSubmit: Bool {
        let codeLength = pairingCodeInput.filter { $0 != "-" && !$0.isWhitespace }.count
        return !isBusy
            && !tailscaleStatus.isLoginRequired
            && !endpointInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && codeLength >= 6
    }

    public func reportLoginFailure(_ message: String) {
        errorMessage = message
    }

    public func pair() async {
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }

        do {
            let pairedStatus = try await connectionUseCase.pair(
                input: PairDeviceInputDto(
                    endpointRaw: endpointInput,
                    pairingCode: pairingCodeInput,
                    deviceName: deviceNameInput
                )
            )
            await finishPairing(with: pairedStatus)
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
            let pairedStatus = try await connectionUseCase.pair(qrURIString: qrURIString, deviceName: deviceNameInput)
            await finishPairing(with: pairedStatus)
        } catch let domainError as DomainError {
            errorMessage = domainError.userMessage
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func finishPairing(with pairedStatus: ConnectionStatusVo) async {
        pairingCodeInput = ""
        await connectionViewModel.handlePaired(status: pairedStatus)
        didPair = true
    }
}
