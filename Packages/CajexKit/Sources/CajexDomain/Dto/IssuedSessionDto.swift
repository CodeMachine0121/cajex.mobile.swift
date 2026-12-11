import Foundation

public struct IssuedSessionDto: Equatable, Sendable {
    public let device: PairedDeviceDto
    public let accessToken: String
    public let accessTokenExpiresAtUnixMilli: Int64
    public let refreshToken: String
    public let refreshTokenExpiresAtUnixMilli: Int64

    public init(
        device: PairedDeviceDto,
        accessToken: String,
        accessTokenExpiresAtUnixMilli: Int64,
        refreshToken: String,
        refreshTokenExpiresAtUnixMilli: Int64
    ) {
        self.device = device
        self.accessToken = accessToken
        self.accessTokenExpiresAtUnixMilli = accessTokenExpiresAtUnixMilli
        self.refreshToken = refreshToken
        self.refreshTokenExpiresAtUnixMilli = refreshTokenExpiresAtUnixMilli
    }

    public func toCredentialEntity(endpointURLString: String) -> DeviceCredential {
        DeviceCredential(
            endpointURLString: endpointURLString,
            deviceId: device.deviceId,
            deviceName: device.name,
            devicePlatform: device.platform,
            accessToken: accessToken,
            accessTokenExpiresAtUnixMilli: accessTokenExpiresAtUnixMilli,
            refreshToken: refreshToken,
            refreshTokenExpiresAtUnixMilli: refreshTokenExpiresAtUnixMilli,
            pairedAtUnixMilli: device.pairedAtUnixMilli
        )
    }
}
