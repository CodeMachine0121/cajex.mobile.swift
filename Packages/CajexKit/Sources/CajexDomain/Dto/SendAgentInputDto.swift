import Foundation

/// Raw bytes to write into an Agent's PTY, exactly as a terminal keyboard would produce them.
public struct SendAgentInputDto: Equatable, Sendable {
    public let agentId: String
    public let bytes: Data

    public init(agentId: String, bytes: Data) {
        self.agentId = agentId
        self.bytes = bytes
    }
}
