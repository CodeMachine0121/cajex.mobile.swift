import Foundation

/// Result of closing a Board: identifiers of the live or queued Agents that were stopped.
public struct CloseBoardResultDto: Equatable, Sendable {
    public let stoppedAgentIds: [String]

    public init(stoppedAgentIds: [String]) {
        self.stoppedAgentIds = stoppedAgentIds
    }
}
