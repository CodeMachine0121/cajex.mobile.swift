import Foundation
import Observation
import CajexDomain

/// Drives the "啟動新 Agent" sheet using `StartAgentDomain` rules:
/// - Dynamically filters permission levels supported by the selected Agent Program.
/// - Automatically adjusts incompatible permission levels when switching programs.
/// - Resolves an empty/whitespace working directory to `project.rootPath`.
@MainActor
@Observable
public final class StartAgentViewModel {
    public let project: ProjectDto
    public let boardDisplayName: String
    public private(set) var isSubmitting: Bool = false
    public private(set) var errorMessage: String?

    private var draft: StartAgentDomain
    private let onSubmitInput: @MainActor (StartAgentInputDto) async -> String?

    public init(
        project: ProjectDto,
        board: String = "",
        boardDisplayName: String? = nil,
        onSubmitInput: @escaping @MainActor (StartAgentInputDto) async -> String?
    ) {
        let trimmedBoard = board.trimmingCharacters(in: .whitespacesAndNewlines)
        self.project = project
        self.boardDisplayName = boardDisplayName ?? (trimmedBoard.isEmpty ? "Main" : trimmedBoard)
        self.draft = StartAgentDomain(project: project, board: trimmedBoard)
        self.onSubmitInput = onSubmitInput
    }

    public var name: String {
        get { draft.name }
        set { draft = draft.updatingName(newValue) }
    }

    public var program: AgentProgramVo {
        get { draft.program }
        set { draft = draft.updatingProgram(newValue) }
    }

    public var permissionLevel: AgentPermissionLevelVo {
        get { draft.permissionLevel }
        set { draft = draft.updatingPermissionLevel(newValue) }
    }

    public var workingDirectory: String {
        get { draft.workingDirectoryInput }
        set { draft = draft.updatingWorkingDirectory(newValue) }
    }

    public var selectablePrograms: [AgentProgramVo] {
        draft.selectablePrograms
    }

    public var supportedPermissionLevels: [AgentPermissionLevelVo] {
        draft.supportedPermissionLevels
    }

    public var resolvedWorkingDirectory: String {
        draft.resolvedWorkingDirectory
    }

    public var canSubmit: Bool {
        !isSubmitting && draft.canSubmit
    }

    public func makeStartInput() -> StartAgentInputDto {
        draft.toInputDto()
    }

    public func clearError() {
        errorMessage = nil
    }

    @discardableResult
    public func submit() async -> Bool {
        guard canSubmit else { return false }
        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }

        let failure = await onSubmitInput(draft.toInputDto())
        errorMessage = failure
        return failure == nil
    }
}
