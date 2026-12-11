import Foundation

public struct AgentListSnapshotDto: Equatable, Sendable {
    public let agents: [AgentDto]
    public let frozenProjectIds: [String]

    public init(agents: [AgentDto], frozenProjectIds: [String]) {
        self.agents = agents
        self.frozenProjectIds = frozenProjectIds
    }
}
