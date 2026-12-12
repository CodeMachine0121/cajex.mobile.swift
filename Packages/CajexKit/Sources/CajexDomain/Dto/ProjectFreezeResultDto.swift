import Foundation

/// Result of `AgentService/FreezeProjects` or `AgentService/ThawProjects`.
public struct ProjectFreezeResultDto: Equatable, Sendable {
    public let projectIds: [String]
    public let agentCount: UInt32

    public init(projectIds: [String], agentCount: UInt32) {
        self.projectIds = projectIds
        self.agentCount = agentCount
    }
}
