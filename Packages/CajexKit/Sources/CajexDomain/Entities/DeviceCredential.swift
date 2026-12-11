import Foundation

/// Clean persistence entity stored exclusively inside iOS Keychain (never UserDefaults or plain files).
public struct DeviceCredential: Codable, Equatable, Sendable {
    public let endpointURLString: String
    public let deviceId: String
    public let deviceName: String
    public let devicePlatform: String
    public let accessToken: String
    public let accessTokenExpiresAtUnixMilli: Int64
    public let refreshToken: String
    public let refreshTokenExpiresAtUnixMilli: Int64
    public let pairedAtUnixMilli: Int64

    public init(
        endpointURLString: String,
        deviceId: String,
        deviceName: String,
        devicePlatform: String,
        accessToken: String,
        accessTokenExpiresAtUnixMilli: Int64,
        refreshToken: String,
        refreshTokenExpiresAtUnixMilli: Int64,
        pairedAtUnixMilli: Int64
    ) {
        self.endpointURLString = endpointURLString
        self.deviceId = deviceId
        self.deviceName = deviceName
        self.devicePlatform = devicePlatform
        self.accessToken = accessToken
        self.accessTokenExpiresAtUnixMilli = accessTokenExpiresAtUnixMilli
        self.refreshToken = refreshToken
        self.refreshTokenExpiresAtUnixMilli = refreshTokenExpiresAtUnixMilli
        self.pairedAtUnixMilli = pairedAtUnixMilli
    }

    public func toDomain() -> DeviceCredentialDomain {
        DeviceCredentialDomain(entity: self)
    }

    public func toPairedDeviceDto() -> PairedDeviceDto {
        PairedDeviceDto(
            deviceId: deviceId,
            name: deviceName,
            platform: devicePlatform,
            pairedAtUnixMilli: pairedAtUnixMilli,
            lastSeenAtUnixMilli: pairedAtUnixMilli,
            revoked: false
        )
    }
}
