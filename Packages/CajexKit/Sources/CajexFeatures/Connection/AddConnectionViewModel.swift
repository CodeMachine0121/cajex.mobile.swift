import Foundation
import Observation
import CajexDomain
import CajexApplication

/// Drives the "新增連線" sheet: embedded Tailscale login state, segmented QR / Manual pairing,
/// auto-formatted 6-digit `NNN-NNN` pairing code, tailnet-only endpoint guard, and the confirm-host step for QR pairing.
@MainActor
@Observable
public final class AddConnectionViewModel {
    public var endpointInput: String
    public var pairingCodeInput: String = ""
    public var deviceNameInput: String

    public private(set) var isBusy: Bool = false
    public private(set) var errorMessage: String?
    public private(set) var didPair: Bool = false
    /// The host a scanned QR code points at, waiting for the user to confirm it. Nothing has been sent to it yet.
    public private(set) var pendingQRPairing: PairingPreviewDto?
    private var pendingQRURIString: String?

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

    public var endpointWarning: String? {
        let trimmed = endpointInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        do {
            _ = try DaemonEndpointVo(rawInput: trimmed)
            return nil
        } catch let domainError as DomainError {
            return domainError.userMessage
        } catch {
            return nil
        }
    }

    public var canSubmit: Bool {
        let codeLength = pairingCodeInput.filter { $0 != "-" && !$0.isWhitespace }.count
        return !isBusy
            && !tailscaleStatus.isLoginRequired
            && !endpointInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && endpointWarning == nil
            && codeLength >= 6
    }

    /// Formats 6-digit numeric pairing codes into `NNN-NNN` as the user types while preserving 8-char alphanumeric codes.
    public func updatePairingCode(_ rawValue: String) {
        let stripped = rawValue
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: " ", with: "")
            .uppercased()

        let formatted: String
        if stripped.allSatisfy(\.isNumber) {
            let limited = String(stripped.prefix(6))
            if limited.count > 3 {
                formatted = "\(limited.prefix(3))-\(limited.dropFirst(3))"
            } else {
                formatted = limited
            }
        } else {
            let filtered = String(stripped.filter { $0.isLetter || $0.isNumber }.prefix(8))
            if filtered.count > 4 {
                formatted = "\(filtered.prefix(4))-\(filtered.dropFirst(4))"
            } else {
                formatted = filtered
            }
        }

        if pairingCodeInput != formatted {
            pairingCodeInput = formatted
        }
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
        } catch is CancellationError {
            return
        } catch let domainError as DomainError {
            errorMessage = domainError.userMessage
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Validates a scanned QR code and stages it for confirmation; the Daemon is not contacted until `confirmQRPairing()`.
    public func reviewScannedQRCode(_ qrURIString: String) {
        errorMessage = nil
        do {
            pendingQRPairing = try connectionUseCase.previewPairing(qrURIString: qrURIString)
            pendingQRURIString = qrURIString
        } catch let domainError as DomainError {
            cancelQRPairing()
            errorMessage = domainError.userMessage
        } catch {
            cancelQRPairing()
            errorMessage = error.localizedDescription
        }
    }

    public func cancelQRPairing() {
        pendingQRPairing = nil
        pendingQRURIString = nil
    }

    /// Pairs with the host the user just confirmed.
    public func confirmQRPairing() async {
        guard let qrURIString = pendingQRURIString else { return }
        cancelQRPairing()
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }

        do {
            let pairedStatus = try await connectionUseCase.pair(qrURIString: qrURIString, deviceName: deviceNameInput)
            await finishPairing(with: pairedStatus)
        } catch is CancellationError {
            return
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
