import Foundation

/// Client-side capability rules mirroring Cajex Daemon's `internal/agentprogram/domain.go`.
/// `AgentProgramService/ListAgentPrograms` is forbidden for remote clients, so mobile enforces
/// supported permission levels per Agent Program locally.
public struct AgentProgramCapabilityDomain: Equatable, Sendable {
    public let program: AgentProgramVo

    public init(program: AgentProgramVo = .daemonDefault) {
        self.program = program
    }

    public init(rawProgram: String) {
        let trimmed = rawProgram.trimmingCharacters(in: .whitespacesAndNewlines)
        self.program = AgentProgramVo(rawValue: trimmed) ?? .daemonDefault
    }

    /// Ordered Agent Programs offered when starting a new remote Agent.
    public var selectablePrograms: [AgentProgramVo] {
        [.daemonDefault, .claudeCode, .antigravity, .codex, .junie, .opencode]
    }

    /// Permission levels accepted by `program`, always including `.programDefault` (`""`).
    /// For `.daemonDefault`, only options guaranteed supported across all known programs are offered.
    public var supportedPermissionLevels: [AgentPermissionLevelVo] {
        switch program {
        case .claudeCode, .codex, .antigravity:
            return [.programDefault, .askEveryTime, .approveEdits, .auto, .approveEverything]
        case .opencode:
            return [.programDefault, .askEveryTime, .approveEdits, .approveEverything]
        case .junie, .daemonDefault:
            return [.programDefault, .approveEdits, .approveEverything]
        }
    }

    /// Whether `permissionLevel` is valid for `program`.
    public func supports(_ permissionLevel: AgentPermissionLevelVo) -> Bool {
        supportedPermissionLevels.contains(permissionLevel)
    }

    /// Preserves `permissionLevel` when supported by `program`; otherwise resets to `.programDefault`.
    public func resolvePermissionLevel(_ permissionLevel: AgentPermissionLevelVo) -> AgentPermissionLevelVo {
        supports(permissionLevel) ? permissionLevel : .programDefault
    }

    /// Resolves a raw permission level wire string when it matches a known `AgentPermissionLevelVo`.
    /// Unknown non-empty values are trimmed and preserved for forward compatibility.
    public func resolveRawPermissionLevel(_ rawPermissionLevel: String) -> String {
        let trimmed = rawPermissionLevel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let knownLevel = AgentPermissionLevelVo(rawValue: trimmed) else {
            return trimmed
        }
        return resolvePermissionLevel(knownLevel).rawValue
    }
}
