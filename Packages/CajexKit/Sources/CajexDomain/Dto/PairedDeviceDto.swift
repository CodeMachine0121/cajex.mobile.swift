import Foundation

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
