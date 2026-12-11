import Foundation

public struct DaemonHealthDto: Equatable, Sendable {
    public let serving: Bool
    public let version: String
    public let processId: Int32

    public init(serving: Bool, version: String, processId: Int32) {
        self.serving = serving
        self.version = version
        self.processId = processId
    }
}

public struct PairedDeviceDto: Equatable, Identifiable, Sendable {
    public var id: String { deviceId }
    public let deviceId: String
    public let name: String
    public let platform: String
    public let pairedAtUnixMilli: Int64
    public let lastSeenAtUnixMilli: Int64
    public let revoked: Bool

    public init(
        deviceId: String,
        name: String,
        platform: String,
        pairedAtUnixMilli: Int64,
        lastSeenAtUnixMilli: Int64,
        revoked: Bool
    ) {
        self.deviceId = deviceId
        self.name = name
        self.platform = platform
        self.pairedAtUnixMilli = pairedAtUnixMilli
        self.lastSeenAtUnixMilli = lastSeenAtUnixMilli
        self.revoked = revoked
    }
}

public struct PairDeviceInputDto: Equatable, Sendable {
    public let endpointRaw: String
    public let pairingCode: String
    public let deviceName: String
    public let devicePlatform: String

    public init(endpointRaw: String, pairingCode: String, deviceName: String, devicePlatform: String = "ios") {
        self.endpointRaw = endpointRaw
        self.pairingCode = pairingCode
        self.deviceName = deviceName
        self.devicePlatform = devicePlatform
    }
}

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

public struct RemoteStatusDto: Equatable, Sendable {
    public let enabled: Bool
    public let hostname: String
    public let magicDnsName: String
    public let tailscaleIps: [String]
    public let endpoint: String
    public let currentDevice: PairedDeviceDto?

    public init(
        enabled: Bool,
        hostname: String,
        magicDnsName: String,
        tailscaleIps: [String],
        endpoint: String,
        currentDevice: PairedDeviceDto?
    ) {
        self.enabled = enabled
        self.hostname = hostname
        self.magicDnsName = magicDnsName
        self.tailscaleIps = tailscaleIps
        self.endpoint = endpoint
        self.currentDevice = currentDevice
    }
}
