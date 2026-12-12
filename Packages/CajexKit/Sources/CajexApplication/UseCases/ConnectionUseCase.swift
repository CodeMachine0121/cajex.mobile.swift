import Foundation
import CajexDomain

/// Coordinates the embedded Tailscale node, the saved host connections (add / switch / delete), one-time device
/// pairing, Keychain credential lifecycle, token rotation, and credential cleanup when a device is revoked.
/// Every credential mutation goes through this single actor so concurrent callers cannot overwrite each other.
public actor ConnectionUseCase {
    private let daemonProxy: any IDaemonProxy
    private let credentialRepository: any ICredentialRepository
    private let clockProxy: any IClockProxy
    private let tailscaleNodeProxy: any ITailscaleNodeProxy
    private var isManuallyDisconnected = false
    private var sessionGeneration: UInt64 = 0
    private var lastKnownStatus: ConnectionStatusVo = .unpaired(endpoint: "", notice: nil)

    public init(
        daemonProxy: any IDaemonProxy,
        credentialRepository: any ICredentialRepository,
        clockProxy: any IClockProxy,
        tailscaleNodeProxy: any ITailscaleNodeProxy
    ) {
        self.daemonProxy = daemonProxy
        self.credentialRepository = credentialRepository
        self.clockProxy = clockProxy
        self.tailscaleNodeProxy = tailscaleNodeProxy
    }

    /// Lists every saved host connection (without exposing secrets to views).
    public func savedConnections() throws -> SavedConnectionsDto {
        try credentialRepository.load().toDomain().toDto()
    }

    /// Evaluates the active Daemon Server connection status.
    /// Pass `respectManualDisconnect: true` for background/network auto-resume so an explicit user disconnect is preserved.
    public func evaluateConnection(
        preferredEndpointRaw: String? = nil,
        respectManualDisconnect: Bool = false
    ) async -> ConnectionStatusVo {
        let saved: SavedConnectionsDomain
        do {
            saved = try credentialRepository.load().toDomain()
        } catch let domainError as DomainError {
            return .tailscaleUnavailable(reason: domainError.userMessage)
        } catch {
            return .tailscaleUnavailable(reason: error.localizedDescription)
        }
        if respectManualDisconnect && isManuallyDisconnected {
            let status = disconnectedStatus(for: saved)
            lastKnownStatus = status
            return status
        }
        sessionGeneration &+= 1
        let generation = sessionGeneration
        return await evaluate(
            saved: saved,
            preferredEndpointRaw: preferredEndpointRaw,
            respectManualDisconnect: respectManualDisconnect,
            generation: generation
        )
    }

    private func evaluate(
        saved: SavedConnectionsDomain,
        preferredEndpointRaw: String?,
        respectManualDisconnect: Bool,
        generation: UInt64
    ) async -> ConnectionStatusVo {
        if respectManualDisconnect && isManuallyDisconnected {
            let status = disconnectedStatus(for: saved)
            lastKnownStatus = status
            return status
        }

        isManuallyDisconnected = false
        let nodeStatus = await tailscaleNodeProxy.start()
        guard !isSuperseded(generation: generation, respectManualDisconnect: respectManualDisconnect) else {
            return currentSupersededStatus()
        }

        let savedCredential = saved.activeCredential
        let targetRaw = savedCredential?.endpointURLString ?? preferredEndpointRaw ?? saved.lastEndpointURLString ?? ""
        guard !targetRaw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return recordStatusIfCurrent(
                .unpaired(endpoint: "", notice: nil),
                generation: generation,
                respectManualDisconnect: respectManualDisconnect
            )
        }

        switch nodeStatus {
        case .needsLogin:
            return recordStatusIfCurrent(
                .tailscaleUnavailable(reason: "尚未登入 Tailscale 網路，請到「連線」頁新增連線並登入。"),
                generation: generation,
                respectManualDisconnect: respectManualDisconnect
            )
        case .starting:
            return recordStatusIfCurrent(
                .tailscaleUnavailable(reason: "內嵌 Tailscale 節點啟動中，就緒後會自動重新連線。"),
                generation: generation,
                respectManualDisconnect: respectManualDisconnect
            )
        case .stopped, .running, .failed:
            break
        }

        let endpoint: DaemonEndpointVo
        do {
            if let savedCredential {
                endpoint = try savedCredential.toDomain().endpoint()
            } else {
                endpoint = try DaemonEndpointVo(rawInput: targetRaw)
            }
        } catch let domainError as DomainError {
            return recordStatusIfCurrent(
                .tailscaleUnavailable(reason: domainError.userMessage),
                generation: generation,
                respectManualDisconnect: respectManualDisconnect
            )
        } catch {
            return recordStatusIfCurrent(
                .tailscaleUnavailable(reason: error.localizedDescription),
                generation: generation,
                respectManualDisconnect: respectManualDisconnect
            )
        }

        let health: DaemonHealthDto
        do {
            health = try await daemonProxy.checkHealth(endpoint: endpoint)
        } catch is CancellationError {
            return currentSupersededStatus()
        } catch let domainError as DomainError {
            return recordStatusIfCurrent(
                .tailscaleUnavailable(reason: domainError.userMessage),
                generation: generation,
                respectManualDisconnect: respectManualDisconnect
            )
        } catch {
            return recordStatusIfCurrent(
                .tailscaleUnavailable(reason: error.localizedDescription),
                generation: generation,
                respectManualDisconnect: respectManualDisconnect
            )
        }

        guard !isSuperseded(generation: generation, respectManualDisconnect: respectManualDisconnect) else {
            return currentSupersededStatus()
        }

        guard health.serving else {
            return recordStatusIfCurrent(
                .tailscaleUnavailable(reason: "Daemon 尚未進入服務狀態"),
                generation: generation,
                respectManualDisconnect: respectManualDisconnect
            )
        }

        guard let existing = savedCredential else {
            return recordStatusIfCurrent(
                .unpaired(endpoint: endpoint.baseURL.absoluteString, notice: nil),
                generation: generation,
                respectManualDisconnect: respectManualDisconnect
            )
        }

        do {
            let active = try await ensureFreshCredential(existing, endpoint: endpoint)
            guard !isSuperseded(generation: generation, respectManualDisconnect: respectManualDisconnect) else {
                return currentSupersededStatus()
            }
            let remoteStatus = try await daemonProxy.getRemoteStatus(endpoint: endpoint, accessToken: active.accessToken)
            guard !isSuperseded(generation: generation, respectManualDisconnect: respectManualDisconnect) else {
                return currentSupersededStatus()
            }
            let resolvedName = remoteStatus.currentDevice?.name ?? active.deviceName
            return recordStatusIfCurrent(
                .connectedAuthenticated(
                    endpoint: endpoint.baseURL.absoluteString,
                    deviceName: resolvedName,
                    daemonVersion: health.version
                ),
                generation: generation,
                respectManualDisconnect: respectManualDisconnect
            )
        } catch is CancellationError {
            return currentSupersededStatus()
        } catch DomainError.unauthenticated {
            guard !isSuperseded(generation: generation, respectManualDisconnect: respectManualDisconnect) else {
                return currentSupersededStatus()
            }
            do {
                try removeCredential(connectionId: existing.toDomain().connectionId)
            } catch let domainError as DomainError {
                return recordStatusIfCurrent(
                    .tailscaleUnavailable(reason: domainError.userMessage),
                    generation: generation,
                    respectManualDisconnect: respectManualDisconnect
                )
            } catch {
                return recordStatusIfCurrent(
                    .tailscaleUnavailable(reason: error.localizedDescription),
                    generation: generation,
                    respectManualDisconnect: respectManualDisconnect
                )
            }
            return recordStatusIfCurrent(
                .unpaired(
                    endpoint: endpoint.baseURL.absoluteString,
                    notice: "此裝置憑證已失效或已在主機端撤銷，已清除該連線的本地憑證，請重新配對。"
                ),
                generation: generation,
                respectManualDisconnect: respectManualDisconnect
            )
        } catch let domainError as DomainError {
            return recordStatusIfCurrent(
                .tailscaleUnavailable(reason: domainError.userMessage),
                generation: generation,
                respectManualDisconnect: respectManualDisconnect
            )
        } catch {
            return recordStatusIfCurrent(
                .tailscaleUnavailable(reason: error.localizedDescription),
                generation: generation,
                respectManualDisconnect: respectManualDisconnect
            )
        }
    }

    /// Pairs this iPhone with a Daemon using the Tailscale address + one-time code (6-digit `NNN-NNN` or 8-char).
    public func pair(input: PairDeviceInputDto) async throws -> ConnectionStatusVo {
        let payload = try PairingPayloadDomain(endpointRaw: input.endpointRaw, codeRaw: input.pairingCode)
        return try await redeemPairing(payload: payload, deviceName: input.deviceName, devicePlatform: input.devicePlatform)
    }

    /// Validates a scanned `cajex://pair?endpoint=...&code=...` QR URI without contacting anyone, returning the host the
    /// user must confirm before `pair(qrURIString:...)` is called.
    public nonisolated func previewPairing(qrURIString: String) throws -> PairingPreviewDto {
        try PairingPayloadDomain(qrURIString: qrURIString).toPreviewDto()
    }

    /// Pairs this iPhone using a scanned `cajex://pair?endpoint=...&code=...` QR URI.
    /// Call `previewPairing(qrURIString:)` first and let the user confirm the host.
    public func pair(qrURIString: String, deviceName: String, devicePlatform: String = "ios") async throws -> ConnectionStatusVo {
        let payload = try PairingPayloadDomain(qrURIString: qrURIString)
        return try await redeemPairing(payload: payload, deviceName: deviceName, devicePlatform: devicePlatform)
    }

    /// Makes another saved host the active connection.
    public func activateConnection(connectionId: String) throws {
        let saved = try credentialRepository.load().toDomain()
        try credentialRepository.save(saved.activating(connectionId: connectionId).toEntity())
        isManuallyDisconnected = false
        sessionGeneration &+= 1
    }

    /// Switches to another saved Daemon Server and immediately verifies & authenticates its session.
    public func selectServer(connectionId: String) async throws -> ConnectionStatusVo {
        let saved = try credentialRepository.load().toDomain()
        let updated = try saved.activating(connectionId: connectionId)
        try credentialRepository.save(updated.toEntity())
        isManuallyDisconnected = false
        sessionGeneration &+= 1
        let generation = sessionGeneration
        return await evaluate(
            saved: updated,
            preferredEndpointRaw: nil,
            respectManualDisconnect: false,
            generation: generation
        )
    }

    /// Explicitly disconnects the active session without deleting local credentials or revoking the paired device.
    public func disconnect() -> ConnectionStatusVo {
        isManuallyDisconnected = true
        sessionGeneration &+= 1
        do {
            let saved = try credentialRepository.load().toDomain()
            let result = disconnectedStatus(for: saved)
            lastKnownStatus = result
            return result
        } catch let domainError as DomainError {
            return .tailscaleUnavailable(reason: domainError.userMessage)
        } catch {
            return .tailscaleUnavailable(reason: error.localizedDescription)
        }
    }

    /// Clears a manual disconnect and reconnects to the active Daemon Server.
    public func reconnect(preferredEndpointRaw: String? = nil) async -> ConnectionStatusVo {
        isManuallyDisconnected = false
        sessionGeneration &+= 1
        return await evaluateConnection(preferredEndpointRaw: preferredEndpointRaw, respectManualDisconnect: false)
    }

    /// Deletes a saved connection: asks the Daemon to revoke this device (best effort) and always removes the
    /// local Keychain credential. The result reports whether the Daemon-side revocation succeeded.
    public func deleteConnection(connectionId: String) async throws -> DeleteConnectionResultDto {
        let saved = try credentialRepository.load().toDomain()
        guard let credential = saved.credential(connectionId: connectionId) else {
            throw DomainError.notFound("找不到連線 \(connectionId)")
        }

        sessionGeneration &+= 1

        let isRemoteRevoked: Bool
        let remoteFailureMessage: String?
        do {
            let endpoint = try credential.toDomain().endpoint()
            let fresh = try await ensureFreshCredential(credential, endpoint: endpoint)
            _ = try await daemonProxy.revokeDevice(endpoint: endpoint, accessToken: fresh.accessToken, deviceId: fresh.deviceId)
            isRemoteRevoked = true
            remoteFailureMessage = nil
        } catch is CancellationError {
            throw CancellationError()
        } catch DomainError.unauthenticated {
            // The Daemon already rejects this device, so there is nothing left to revoke remotely.
            isRemoteRevoked = true
            remoteFailureMessage = nil
        } catch let domainError as DomainError {
            isRemoteRevoked = false
            remoteFailureMessage = domainError.userMessage
        } catch {
            isRemoteRevoked = false
            remoteFailureMessage = error.localizedDescription
        }

        let latestSaved = try credentialRepository.load().toDomain()
        let wasActive = latestSaved.activeConnectionId == connectionId
        if latestSaved.credential(connectionId: connectionId) != nil {
            try credentialRepository.save(latestSaved.removing(connectionId: connectionId).toEntity())
        }
        if wasActive {
            isManuallyDisconnected = false
        }
        sessionGeneration &+= 1
        return DeleteConnectionResultDto(
            connectionId: connectionId,
            isRemoteRevoked: isRemoteRevoked,
            remoteFailureMessage: remoteFailureMessage
        )
    }

    /// Executes a remote RPC using the active connection's Device Token.
    /// For idempotent reads (`isIdempotent: true`), an expired token triggers a single refresh-and-retry.
    /// For non-idempotent mutations (`isIdempotent: false`), it NEVER auto-retries after sending the request.
    /// If the Daemon reports `.unauthenticated` (e.g. device revoked), that connection's credential is wiped immediately.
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
                    try removeCredential(connectionId: credential.toDomain().connectionId)
                    throw DomainError.unauthenticated(refreshDetail)
                }
            }
            try removeCredential(connectionId: credential.toDomain().connectionId)
            throw DomainError.unauthenticated(detail)
        }
    }

    /// Acquires a valid endpoint and access token for opening a live server stream.
    public func authorizedStreamContext() async throws -> (endpoint: DaemonEndpointVo, accessToken: String) {
        let (endpoint, credential) = try await loadActiveEndpointAndCredential()
        return (endpoint, credential.accessToken)
    }

    private func redeemPairing(payload: PairingPayloadDomain, deviceName: String, devicePlatform: String) async throws -> ConnectionStatusVo {
        isManuallyDisconnected = false
        sessionGeneration &+= 1
        let generation = sessionGeneration
        if case .needsLogin = await tailscaleNodeProxy.start() {
            throw DomainError.tailscaleUnavailable("尚未登入 Tailscale 網路，請先點選「登入 Tailscale 網路」。")
        }
        let health = try await daemonProxy.checkHealth(endpoint: payload.endpoint)
        let trimmedName = deviceName.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveName = trimmedName.isEmpty ? "iPhone" : trimmedName
        let issued = try await daemonProxy.pairDevice(
            endpoint: payload.endpoint,
            code: payload.normalizedCode,
            deviceName: effectiveName,
            devicePlatform: devicePlatform
        )
        let entity = issued.toCredentialEntity(endpointURLString: payload.endpoint.baseURL.absoluteString)
        let saved = try credentialRepository.load().toDomain()
        try credentialRepository.save(saved.upserting(entity, activate: true).toEntity())
        let status: ConnectionStatusVo = .connectedAuthenticated(
            endpoint: payload.endpoint.baseURL.absoluteString,
            deviceName: issued.device.name,
            daemonVersion: health.version
        )
        if generation == sessionGeneration {
            lastKnownStatus = status
        }
        return status
    }

    private func loadActiveEndpointAndCredential() async throws -> (DaemonEndpointVo, DeviceCredential) {
        if isManuallyDisconnected {
            throw DomainError.failedPrecondition("目前已手動中斷連線，請先重新連線至 Daemon Server。")
        }
        guard let stored = try credentialRepository.load().toDomain().activeCredential else {
            throw DomainError.unauthenticated("尚未配對裝置")
        }
        let endpoint = try stored.toDomain().endpoint()
        let active = try await ensureFreshCredential(stored, endpoint: endpoint)
        return (endpoint, active)
    }

    private func ensureFreshCredential(_ stored: DeviceCredential, endpoint: DaemonEndpointVo) async throws -> DeviceCredential {
        if stored.toDomain().isAccessTokenUsable(at: clockProxy.now()) {
            return stored
        }
        return try await refreshCredential(stored, endpoint: endpoint)
    }

    private func refreshCredential(_ stored: DeviceCredential, endpoint: DaemonEndpointVo) async throws -> DeviceCredential {
        let connectionId = stored.toDomain().connectionId
        guard stored.toDomain().isRefreshTokenUsable(at: clockProxy.now()) else {
            try removeCredential(connectionId: connectionId)
            throw DomainError.unauthenticated("Refresh Token 已過期")
        }
        let rotated: IssuedSessionDto
        do {
            rotated = try await daemonProxy.refreshDeviceToken(endpoint: endpoint, refreshToken: stored.refreshToken)
        } catch DomainError.unauthenticated(let detail) {
            try removeCredential(connectionId: connectionId)
            throw DomainError.unauthenticated(detail)
        }
        let updated = rotated.toCredentialEntity(endpointURLString: endpoint.baseURL.absoluteString)
        let saved = try credentialRepository.load().toDomain()
        guard saved.credential(connectionId: connectionId) != nil else {
            throw DomainError.unauthenticated("此連線已移除")
        }
        try credentialRepository.save(saved.upserting(updated, activate: false).toEntity())
        return updated
    }

    private func removeCredential(connectionId: String) throws {
        let saved = try credentialRepository.load().toDomain()
        guard saved.credential(connectionId: connectionId) != nil else { return }
        try credentialRepository.save(saved.removing(connectionId: connectionId).toEntity())
    }

    private func isSuperseded(generation: UInt64, respectManualDisconnect: Bool) -> Bool {
        generation != sessionGeneration || (respectManualDisconnect && isManuallyDisconnected) || Task.isCancelled
    }

    private func currentSupersededStatus() -> ConnectionStatusVo {
        if isManuallyDisconnected {
            do {
                let saved = try credentialRepository.load().toDomain()
                return disconnectedStatus(for: saved)
            } catch {
                return lastKnownStatus
            }
        }
        return lastKnownStatus
    }

    private func recordStatusIfCurrent(
        _ status: ConnectionStatusVo,
        generation: UInt64,
        respectManualDisconnect: Bool
    ) -> ConnectionStatusVo {
        guard !isSuperseded(generation: generation, respectManualDisconnect: respectManualDisconnect) else {
            return currentSupersededStatus()
        }
        lastKnownStatus = status
        return status
    }

    private func disconnectedStatus(for saved: SavedConnectionsDomain) -> ConnectionStatusVo {
        if let active = saved.activeCredential {
            return .disconnected(endpoint: active.endpointURLString, host: active.toDomain().hostDisplayName)
        }
        return .unpaired(endpoint: "", notice: nil)
    }
}
