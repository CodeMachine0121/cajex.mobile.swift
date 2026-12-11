import Foundation

public enum AgentStatusVo: String, Equatable, Hashable, Sendable {
    case starting
    case running
    case exited
    case queued
    case frozen
    case unknown

    public var isLive: Bool {
        self == .starting || self == .running || self == .queued || self == .frozen
    }

    public var displayLabel: String {
        switch self {
        case .starting: return "啟動中"
        case .running: return "執行中"
        case .exited: return "已結束"
        case .queued: return "排隊中"
        case .frozen: return "已凍結"
        case .unknown: return "未知"
        }
    }
}

public struct AgentDto: Equatable, Identifiable, Hashable, Sendable {
    public var id: String { agentId }
    public let agentId: String
    public let projectId: String
    public let name: String
    public let workingDirectory: String
    public let program: String
    public let model: String
    public let role: String
    public let status: AgentStatusVo
    public let exitCode: Int32?
    public let createdAtUnixMilli: Int64

    public init(
        agentId: String,
        projectId: String,
        name: String,
        workingDirectory: String,
        program: String,
        model: String = "",
        role: String = "",
        status: AgentStatusVo,
        exitCode: Int32? = nil,
        createdAtUnixMilli: Int64 = 0
    ) {
        self.agentId = agentId
        self.projectId = projectId
        self.name = name
        self.workingDirectory = workingDirectory
        self.program = program
        self.model = model
        self.role = role
        self.status = status
        self.exitCode = exitCode
        self.createdAtUnixMilli = createdAtUnixMilli
    }
}

public struct StartAgentInputDto: Equatable, Sendable {
    public let projectId: String
    public let name: String
    public let workingDirectory: String
    public let program: String
    public let permissionLevel: String

    public init(
        projectId: String,
        name: String,
        workingDirectory: String = "",
        program: String = "",
        permissionLevel: String = ""
    ) {
        self.projectId = projectId
        self.name = name
        self.workingDirectory = workingDirectory
        self.program = program
        self.permissionLevel = permissionLevel
    }
}

public struct SendAgentInputDto: Equatable, Sendable {
    public let agentId: String
    public let text: String
    public let appendNewline: Bool

    public init(agentId: String, text: String, appendNewline: Bool = true) {
        self.agentId = agentId
        self.text = text
        self.appendNewline = appendNewline
    }

    public func encodedPayload() -> Data {
        let payload = appendNewline ? (text + "\r") : text
        return Data(payload.utf8)
    }
}

public struct AgentListSnapshotDto: Equatable, Sendable {
    public let agents: [AgentDto]
    public let frozenProjectIds: [String]

    public init(agents: [AgentDto], frozenProjectIds: [String]) {
        self.agents = agents
        self.frozenProjectIds = frozenProjectIds
    }
}
