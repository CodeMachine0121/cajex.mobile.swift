import Foundation

/// Encapsulates Device Token expiry evaluation and refresh decisions.
public struct DeviceCredentialDomain: Equatable, Sendable {
    public let entity: DeviceCredential

    /// Refresh slightly ahead of expiry so mobile requests do not hit avoidable 401s.
    private let proactiveRefreshSkewSeconds: TimeInterval = 120

    public init(entity: DeviceCredential) {
        self.entity = entity
    }

    /// Stable identity of a saved connection: this device on that host.
    public var connectionId: String {
        "\(entity.deviceId)@\(entity.endpointURLString)"
    }

    public var hostDisplayName: String {
        URLComponents(string: entity.endpointURLString)?.host ?? entity.endpointURLString
    }

    public func isAccessTokenUsable(at now: Date) -> Bool {
        let expiresAt = Date(timeIntervalSince1970: TimeInterval(entity.accessTokenExpiresAtUnixMilli) / 1000.0)
        return !entity.accessToken.isEmpty && now.addingTimeInterval(proactiveRefreshSkewSeconds) < expiresAt
    }

    public func isRefreshTokenUsable(at now: Date) -> Bool {
        let expiresAt = Date(timeIntervalSince1970: TimeInterval(entity.refreshTokenExpiresAtUnixMilli) / 1000.0)
        return !entity.refreshToken.isEmpty && now < expiresAt
    }

    /// The saved Daemon endpoint. A connection saved before the tailnet-only rule (or tampered with) fails here with
    /// guidance to delete it and pair again, instead of being contacted.
    public func endpoint() throws -> DaemonEndpointVo {
        do {
            return try DaemonEndpointVo(rawInput: entity.endpointURLString)
        } catch DomainError.invalidEndpoint(let detail) {
            throw DomainError.invalidEndpoint(
                "已儲存的連線「\(hostDisplayName)」無法再使用：\(detail)。請在「連線」頁刪除此連線，再重新掃描配對。"
            )
        }
    }

    public func toEntity() -> DeviceCredential {
        entity
    }

    public func toDto(isActive: Bool) -> SavedConnectionDto {
        SavedConnectionDto(
            connectionId: connectionId,
            endpoint: entity.endpointURLString,
            host: hostDisplayName,
            deviceName: entity.deviceName,
            devicePlatform: entity.devicePlatform,
            pairedAtUnixMilli: entity.pairedAtUnixMilli,
            isActive: isActive
        )
    }
}
