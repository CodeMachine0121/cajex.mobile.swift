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

    public func endpoint() throws -> DaemonEndpointVo {
        try DaemonEndpointVo(rawInput: entity.endpointURLString)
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
