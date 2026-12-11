import Foundation

public struct SavedConnectionsDto: Equatable, Sendable {
    public let connections: [SavedConnectionDto]
    public let activeConnectionId: String?
    public let lastEndpoint: String

    public init(connections: [SavedConnectionDto], activeConnectionId: String?, lastEndpoint: String) {
        self.connections = connections
        self.activeConnectionId = activeConnectionId
        self.lastEndpoint = lastEndpoint
    }
}
