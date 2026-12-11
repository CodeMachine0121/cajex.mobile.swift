import Foundation

/// One saved Mac / Cajex host connection as shown in the connections list (no secrets).
public struct SavedConnectionDto: Equatable, Identifiable, Hashable, Sendable {
    public var id: String { connectionId }
    public let connectionId: String
    public let endpoint: String
    public let host: String
    public let deviceName: String
    public let devicePlatform: String
    public let pairedAtUnixMilli: Int64
    public let isActive: Bool

    public init(
        connectionId: String,
        endpoint: String,
        host: String,
        deviceName: String,
        devicePlatform: String,
        pairedAtUnixMilli: Int64,
        isActive: Bool
    ) {
        self.connectionId = connectionId
        self.endpoint = endpoint
        self.host = host
        self.deviceName = deviceName
        self.devicePlatform = devicePlatform
        self.pairedAtUnixMilli = pairedAtUnixMilli
        self.isActive = isActive
    }
}
