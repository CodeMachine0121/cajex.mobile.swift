import Foundation

/// Clean persistence entity: every paired host connection plus which one is active.
/// Stored as a single item inside iOS Keychain (never UserDefaults or plain files).
public struct SavedConnections: Codable, Equatable, Sendable {
    public let credentials: [DeviceCredential]
    public let activeConnectionId: String?
    /// Last Daemon endpoint the user paired with; prefilled when adding another connection.
    public let lastEndpointURLString: String?

    public init(
        credentials: [DeviceCredential] = [],
        activeConnectionId: String? = nil,
        lastEndpointURLString: String? = nil
    ) {
        self.credentials = credentials
        self.activeConnectionId = activeConnectionId
        self.lastEndpointURLString = lastEndpointURLString
    }

    public func toDomain() -> SavedConnectionsDomain {
        SavedConnectionsDomain(entity: self)
    }
}
