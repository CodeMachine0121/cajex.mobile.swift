import Foundation

/// Business rules for preparing a remote `AgentService/StartAgent` request:
/// - Falls back to `project.rootPath` whenever the working directory input is empty or whitespace-only.
/// - Restricts selectable permission levels to those supported by the chosen Agent Program.
/// - Auto-adjusts incompatible permission levels whenever the Agent Program changes.
public struct StartAgentDomain: Equatable, Sendable {
    public let project: ProjectDto
    public let name: String
    public let program: AgentProgramVo
    public let permissionLevel: AgentPermissionLevelVo
    public let workingDirectoryInput: String

    public init(
        project: ProjectDto,
        name: String = "mobile-agent",
        program: AgentProgramVo = .claudeCode,
        permissionLevel: AgentPermissionLevelVo = .approveEdits,
        workingDirectoryInput: String = ""
    ) {
        self.project = project
        self.name = name
        self.program = program
        self.permissionLevel = AgentProgramCapabilityDomain(program: program)
            .resolvePermissionLevel(permissionLevel)
        self.workingDirectoryInput = workingDirectoryInput
    }

    public var capability: AgentProgramCapabilityDomain {
        AgentProgramCapabilityDomain(program: program)
    }

    public var selectablePrograms: [AgentProgramVo] {
        capability.selectablePrograms
    }

    public var supportedPermissionLevels: [AgentPermissionLevelVo] {
        capability.supportedPermissionLevels
    }

    public var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var canSubmit: Bool {
        !trimmedName.isEmpty
    }

    /// Trimmed custom working directory, or `project.rootPath` when left blank/whitespace-only.
    public var resolvedWorkingDirectory: String {
        let trimmed = workingDirectoryInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return trimmed
        }
        return project.rootPath.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public func updatingName(_ newName: String) -> StartAgentDomain {
        StartAgentDomain(
            project: project,
            name: newName,
            program: program,
            permissionLevel: permissionLevel,
            workingDirectoryInput: workingDirectoryInput
        )
    }

    public func updatingProgram(_ newProgram: AgentProgramVo) -> StartAgentDomain {
        StartAgentDomain(
            project: project,
            name: name,
            program: newProgram,
            permissionLevel: permissionLevel,
            workingDirectoryInput: workingDirectoryInput
        )
    }

    public func updatingPermissionLevel(_ newPermissionLevel: AgentPermissionLevelVo) -> StartAgentDomain {
        StartAgentDomain(
            project: project,
            name: name,
            program: program,
            permissionLevel: newPermissionLevel,
            workingDirectoryInput: workingDirectoryInput
        )
    }

    public func updatingWorkingDirectory(_ newWorkingDirectory: String) -> StartAgentDomain {
        StartAgentDomain(
            project: project,
            name: name,
            program: program,
            permissionLevel: permissionLevel,
            workingDirectoryInput: newWorkingDirectory
        )
    }

    /// Converts the validated start-agent configuration into the DTO accepted by `AgentControlUseCase`.
    public func toInputDto() -> StartAgentInputDto {
        StartAgentInputDto(
            projectId: project.projectId,
            name: trimmedName,
            workingDirectory: resolvedWorkingDirectory,
            program: program.rawValue,
            permissionLevel: permissionLevel.rawValue
        )
    }
}
