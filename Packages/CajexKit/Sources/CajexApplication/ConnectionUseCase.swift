import Foundation
import CajexDomain

/// Coordinates Tailscale reachability, one-time device pairing, Keychain credential lifecycle, token rotation,
/// and automatic credential cleanup when a paired device is revoked on the Daemon.
public actor ConnectionUseCase {
    private let remoteProxy: any IDaemonRemoteProxy
    private let credentialRepository: any ICredentialRepository
    private let clockProxy: any IClockProxy

    public init(
        remoteProxy: any IDaemonRemoteProxy,
        credentialRepository: any ICredentialRepository,
        clockProxy: any IClockProxy
    ) {
        self.remoteProxy = remoteProxy
        self.credentialRepository = credentialRepository
        self.clockProxy = clockProxy
    }

    /// Loads any saved Keychain credential summary (without exposing secrets to views).
    public func savedEndpointAndDevice() -> (endpoint: String, device: PairedDeviceDto)? {
        guard let credential = try? credentialRepository.load() else { return nil }
        return (credential.endpointURLString, credential.toPairedDeviceDto())
    }

    /// Evaluates the exact four-state connection status required by the specification (§4.1).
    public func evaluateConnection(preferredEndpointRaw: String? = nil) async -> ConnectionStatusVo {
        let savedCredential: DeviceCredential?
        do {
            savedCredential = try credentialRepository.load()
        } catch {
            return .tailscaleUnavailable(reason: "無法讀取 Keychain 憑證：\(error.localizedDescription)")
        }

        let targetRaw = savedCredential?.endpointURLString ?? preferredEndpointRaw ?? ""
        guard !targetRaw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .unpaired(endpoint: "", notice: nil)
        }

        let endpoint: DaemonEndpointVo
        do {
            endpoint = try DaemonEndpointVo(rawInput: targetRaw)
        } catch let domainError as DomainError {
            return .tailscaleUnavailable(reason: domainError.userMessage)
        } catch {
            return .tailscaleUnavailable(reason: error.localizedDescription)
        }

        let health: DaemonHealthDto
        do {
            health = try await remoteProxy.checkHealth(endpoint: endpoint)
        } catch let domainError as DomainError {
            return .tailscaleUnavailable(reason: domainError.userMessage)
        } catch {
            return .tailscaleUnavailable(reason: error.localizedDescription)
        }

        guard health.serving else {
            return .tailscaleUnavailable(reason: "Daemon 尚未進入服務狀態")
        }

        guard let existing = savedCredential else {
            return .unpaired(endpoint: endpoint.baseURL.absoluteString, notice: nil)
        }

        do {
            let active = try await ensureFreshCredential(existing, endpoint: endpoint)
            let remoteStatus = try await remoteProxy.getRemoteStatus(endpoint: endpoint, accessToken: active.accessToken)
            let resolvedName = remoteStatus.currentDevice?.name ?? active.deviceName
            return .connectedAuthenticated(
                endpoint: endpoint.baseURL.absoluteString,
                deviceName: resolvedName,
                daemonVersion: health.version
            )
        } catch DomainError.unauthenticated {
            try? credentialRepository.clear()
            return .unpaired(
                endpoint: endpoint.baseURL.absoluteString,
                notice: "此裝置憑證已失效或已在主機端撤銷，已清除本地憑證，請重新配對。"
            )
        } catch let domainError as DomainError {
            return .tailscaleUnavailable(reason: domainError.userMessage)
        } catch {
            return .tailscaleUnavailable(reason: error.localizedDescription)
        }
    }

    /// Pairs this iPhone with the Daemon using manual Tailscale endpoint + one-time code.
    public func pair(input: PairDeviceInputDto) async throws -> ConnectionStatusVo {
        let payload = try PairingPayloadDomain(endpointRaw: input.endpointRaw, codeRaw: input.pairingCode)
        return try await redeemPairing(payload: payload, deviceName: input.deviceName, devicePlatform: input.devicePlatform)
    }

    /// Pairs this iPhone using a scanned `cajex://pair?endpoint=...&code=...` QR URI.
    public func pair(qrURIString: String, deviceName: String, devicePlatform: String = "ios") async throws -> ConnectionStatusVo {
        let payload = try PairingPayloadDomain(qrURIString: qrURIString)
        return try await redeemPairing(payload: payload, deviceName: deviceName, devicePlatform: devicePlatform)
    }

    /// Executes a remote RPC using the active Keychain Device Token.
    /// For idempotent reads (`isIdempotent: true`), an expired token triggers a single refresh-and-retry.
    /// For non-idempotent mutations (`isIdempotent: false`), it NEVER auto-retries after sending the request.
    /// If the Daemon reports `.unauthenticated` (e.g. device revoked), local Keychain credentials are wiped immediately.
    public func executeAuthorized<T: Sendable>(
        isIdempotent: Bool,
        operation: @Sendable (DaemonEndpointVo, String) async throws -> T
    ) async throws -> T {
        let (endpoint, credential) = try await loadActiveEndpointAndCredential()
        do {
            return try await operation(endpoint, credential.accessToken)
        } catch DomainError.unauthenticated(let detail) {
            if isIdempotent {
                do {
                    let refreshed = try await refreshCredential(credential, endpoint: endpoint)
                    return try await operation(endpoint, refreshed.accessToken)
                } catch DomainError.unauthenticated(let refreshDetail) {
                    try? credentialRepository.clear()
                    throw DomainError.unauthenticated(refreshDetail)
                }
            }
            try? credentialRepository.clear()
            throw DomainError.unauthenticated(detail)
        }
    }

    /// Acquires a valid endpoint and access token for opening a live server stream.
    public func authorizedStreamContext() async throws -> (endpoint: DaemonEndpointVo, accessToken: String) {
        let (endpoint, credential) = try await loadActiveEndpointAndCredential()
        return (endpoint, credential.accessToken)
    }

    /// Unpairs this device locally (and optionally requests remote revocation on the Daemon).
    public func unpairCurrentDevice(revokeOnDaemon: Bool) async -> ConnectionStatusVo {
        let saved = try? credentialRepository.load()
        if revokeOnDaemon,
           let saved,
           let endpoint = try? saved.toDomain().endpoint()
        {
            _ = try? await remoteProxy.revokeDevice(endpoint: endpoint, accessToken: saved.accessToken, deviceId: saved.deviceId)
        }
        try? credentialRepository.clear()
        return .unpaired(endpoint: saved?.endpointURLString ?? "", notice: "已解除配對並清除 Keychain 憑證。")
    }

    private func redeemPairing(payload: PairingPayloadDomain, deviceName: String, devicePlatform: String) async throws -> ConnectionStatusVo {
        let health = try await remoteProxy.checkHealth(endpoint: payload.endpoint)
        let trimmedName = deviceName.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveName = trimmedName.isEmpty ? "iPhone" : trimmedName
        let issued = try await remoteProxy.pairDevice(
            endpoint: payload.endpoint,
            code: payload.normalizedCode,
            deviceName: effectiveName,
            devicePlatform: devicePlatform
        )
        let entity = issued.toCredentialEntity(endpointURLString: payload.endpoint.baseURL.absoluteString)
        try credentialRepository.save(entity)
        return .connectedAuthenticated(
            endpoint: payload.endpoint.baseURL.absoluteString,
            deviceName: issued.device.name,
            daemonVersion: health.version
        )
    }

    private func loadActiveEndpointAndCredential() async throws -> (DaemonEndpointVo, DeviceCredential) {
        guard let stored = try credentialRepository.load() else {
            throw DomainError.unauthenticated("尚未配對裝置")
        }
        let endpoint = try stored.toDomain().endpoint()
        let active = try await ensureFreshCredential(stored, endpoint: endpoint)
        return (endpoint, active)
    }

    private func ensureFreshCredential(_ stored: DeviceCredential, endpoint: DaemonEndpointVo) async throws -> DeviceCredential {
        let domain = stored.toDomain()
        if domain.isAccessTokenUsable(at: clockProxy.now()) {
            return stored
        }
        return try await refreshCredential(stored, endpoint: endpoint)
    }

    private func refreshCredential(_ stored: DeviceCredential, endpoint: DaemonEndpointVo) async throws -> DeviceCredential {
        let domain = stored.toDomain()
        guard domain.isRefreshTokenUsable(at: clockProxy.now()) else {
            try? credentialRepository.clear()
            throw DomainError.unauthenticated("Refresh Token 已過期")
        }
        do {
            let rotated = try await remoteProxy.refreshDeviceToken(endpoint: endpoint, refreshToken: stored.refreshToken)
            let updated = rotated.toCredentialEntity(endpointURLString: endpoint.baseURL.absoluteString)
            try credentialRepository.save(updated)
            return updated
        } catch DomainError.unauthenticated(let detail) {
            try? credentialRepository.clear()
            throw DomainError.unauthenticated(detail)
        }
    }
}
