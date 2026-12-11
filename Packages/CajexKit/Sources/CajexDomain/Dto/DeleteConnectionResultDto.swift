import Foundation

/// Outcome of deleting a saved connection. The local credential is always removed;
/// `remoteFailureMessage` is set when the Daemon could not be asked to revoke this device.
public struct DeleteConnectionResultDto: Equatable, Sendable {
    public let connectionId: String
    public let isRemoteRevoked: Bool
    public let remoteFailureMessage: String?

    public init(connectionId: String, isRemoteRevoked: Bool, remoteFailureMessage: String?) {
        self.connectionId = connectionId
        self.isRemoteRevoked = isRemoteRevoked
        self.remoteFailureMessage = remoteFailureMessage
    }
}
