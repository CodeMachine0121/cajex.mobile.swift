import Foundation

public struct AgentDto: Equatable, Identifiable, Hashable, Sendable {
    public var id: String { agentId }
    public let agentId: String
    public let projectId: String
    public let name: String
    public let workingDirectory: String
    public let program: String
    public let model: String
    public let role: String
    public let permissionLevel: String
    public let status: AgentStatusVo
    public let exitCode: Int32?
    public let exitReason: AgentExitReasonVo
    public let createdAtUnixMilli: Int64
    public let boardId: String
    public let boardName: String

    public init(
        agentId: String,
        projectId: String,
        name: String,
        workingDirectory: String,
        program: String,
        model: String = "",
        role: String = "",
        permissionLevel: String = "",
        status: AgentStatusVo,
        exitCode: Int32? = nil,
        exitReason: AgentExitReasonVo = .unspecified,
        createdAtUnixMilli: Int64 = 0,
        boardId: String = "",
        boardName: String = ""
    ) {
        self.agentId = agentId
        self.projectId = projectId
        self.name = name
        self.workingDirectory = workingDirectory
        self.program = program
        self.model = model
        self.role = role
        self.permissionLevel = permissionLevel
        self.status = status
        self.exitCode = exitCode
        self.exitReason = exitReason
        self.createdAtUnixMilli = createdAtUnixMilli
        self.boardId = boardId
        self.boardName = boardName
    }

    /// Human-readable permission level label consistent with `AgentPermissionLevelVo`,
    /// falling back to the raw value for unrecognized future levels.
    public var permissionLevelDisplayLabel: String {
        let trimmed = permissionLevel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        return AgentPermissionLevelVo(rawValue: trimmed)?.shortDisplayLabel ?? trimmed
    }
}
