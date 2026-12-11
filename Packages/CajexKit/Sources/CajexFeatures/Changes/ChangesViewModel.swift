import Foundation
import Observation
import CajexDomain
import CajexApplication

@MainActor
@Observable
public final class ChangesViewModel {
    public private(set) var worktrees: [WorktreeDto] = []
    public private(set) var summariesByWorktreeId: [String: ChangeSummaryDto] = [:]
    public private(set) var isLoading: Bool = false
    public private(set) var isMutating: Bool = false
    public private(set) var feedbackMessage: String?
    public private(set) var errorMessage: String?

    private let project: ProjectDto
    private let workspaceUseCase: ProjectWorkspaceUseCase
    private let connectionViewModel: ConnectionViewModel

    public init(
        project: ProjectDto,
        workspaceUseCase: ProjectWorkspaceUseCase,
        connectionViewModel: ConnectionViewModel
    ) {
        self.project = project
        self.workspaceUseCase = workspaceUseCase
        self.connectionViewModel = connectionViewModel
    }

    public func reload() async {
        guard connectionViewModel.status.isAuthenticated else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let loadedWorktrees = try await workspaceUseCase.listWorktrees(projectId: project.projectId)
            worktrees = loadedWorktrees

            var summaries: [String: ChangeSummaryDto] = [:]
            for worktree in loadedWorktrees {
                // A worktree whose summary fails to load is simply shown without a summary; other worktrees still render.
                if let summary = try? await workspaceUseCase.loadChangeSummary(
                    projectId: project.projectId,
                    worktreeId: worktree.worktreeId
                ) {
                    summaries[worktree.worktreeId] = summary
                }
            }
            summariesByWorktreeId = summaries
        } catch let domainError as DomainError {
            errorMessage = domainError.userMessage
            await connectionViewModel.handleAuthorizationFailureIfNeeded(domainError)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func mergeWorktree(_ worktree: WorktreeDto, removeAfterMerge: Bool) async {
        isMutating = true
        errorMessage = nil
        feedbackMessage = nil
        defer { isMutating = false }

        do {
            let result = try await workspaceUseCase.mergeWorktree(
                worktreeId: worktree.worktreeId,
                removeAfterMerge: removeAfterMerge
            )
            if result.merged {
                feedbackMessage = "已合併 \(worktree.branch) 至 \(result.baseBranch)（\(result.mergedCommit.prefix(8))）"
            } else {
                errorMessage = "合併發生衝突（\(result.conflictingPaths.joined(separator: ", "))），請回到本機處理。"
            }
            await reload()
        } catch let domainError as DomainError {
            errorMessage = domainError.userMessage
            await connectionViewModel.handleAuthorizationFailureIfNeeded(domainError)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func removeWorktree(_ worktree: WorktreeDto) async {
        isMutating = true
        errorMessage = nil
        feedbackMessage = nil
        defer { isMutating = false }

        do {
            try await workspaceUseCase.removeWorktree(worktreeId: worktree.worktreeId, force: false)
            feedbackMessage = "已刪除 Worktree：\(worktree.branch)"
            await reload()
        } catch let domainError as DomainError {
            errorMessage = domainError.userMessage
            await connectionViewModel.handleAuthorizationFailureIfNeeded(domainError)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
