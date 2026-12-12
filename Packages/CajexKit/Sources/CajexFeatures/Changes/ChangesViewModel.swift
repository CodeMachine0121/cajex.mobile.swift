import Foundation
import Observation
import CajexDomain
import CajexApplication

@MainActor
@Observable
public final class ChangesViewModel {
    public private(set) var project: ProjectDto?
    public private(set) var worktrees: [WorktreeDto] = []
    public private(set) var selectedWorktreeId: String?
    public private(set) var summariesByWorktreeId: [String: ChangeSummaryDto] = [:]
    public private(set) var summaryErrorsByWorktreeId: [String: String] = [:]
    public private(set) var isLoading: Bool = false
    public private(set) var isMutating: Bool = false
    public private(set) var togglingPaths: Set<String> = []
    public private(set) var feedbackMessage: String?
    public private(set) var errorMessage: String?

    private let workspaceUseCase: ProjectWorkspaceUseCase
    private let connectionViewModel: ConnectionViewModel

    public init(
        project: ProjectDto? = nil,
        workspaceUseCase: ProjectWorkspaceUseCase,
        connectionViewModel: ConnectionViewModel
    ) {
        self.project = project
        self.workspaceUseCase = workspaceUseCase
        self.connectionViewModel = connectionViewModel
    }

    public var selectedWorktree: WorktreeDto? {
        if let selectedWorktreeId, let match = worktrees.first(where: { $0.worktreeId == selectedWorktreeId }) {
            return match
        }
        return worktrees.first
    }

    public var selectedSummary: ChangeSummaryDto? {
        guard let worktree = selectedWorktree else { return nil }
        return summariesByWorktreeId[worktree.worktreeId]
    }

    public var selectedSummaryError: String? {
        guard let worktree = selectedWorktree else { return nil }
        return summaryErrorsByWorktreeId[worktree.worktreeId]
    }

    public var totalUnviewedCount: Int {
        guard let summary = selectedSummary else { return 0 }
        return max(0, Int(summary.fileCount - summary.viewedCount))
    }

    public func setProject(_ nextProject: ProjectDto?) async {
        let changed = project?.projectId != nextProject?.projectId
        project = nextProject
        if changed {
            worktrees = []
            selectedWorktreeId = nil
            summariesByWorktreeId = [:]
            summaryErrorsByWorktreeId = [:]
            feedbackMessage = nil
            errorMessage = nil
        }
        if nextProject != nil {
            await reload()
        }
    }

    public func selectWorktree(worktreeId: String) {
        selectedWorktreeId = worktreeId
    }

    public func reload() async {
        guard connectionViewModel.status.isAuthenticated, let project else {
            worktrees = []
            summariesByWorktreeId = [:]
            summaryErrorsByWorktreeId = [:]
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let loadedWorktrees = try await workspaceUseCase.listWorktrees(projectId: project.projectId)
            worktrees = loadedWorktrees
            if let currentId = selectedWorktreeId, loadedWorktrees.contains(where: { $0.worktreeId == currentId }) {
                selectedWorktreeId = currentId
            } else {
                selectedWorktreeId = loadedWorktrees.first?.worktreeId
            }

            var summaries: [String: ChangeSummaryDto] = [:]
            var summaryErrors: [String: String] = [:]
            for worktree in loadedWorktrees {
                try Task.checkCancellation()
                do {
                    let summary = try await workspaceUseCase.loadChangeSummary(
                        projectId: project.projectId,
                        worktreeId: worktree.worktreeId
                    )
                    summaries[worktree.worktreeId] = summary
                } catch is CancellationError {
                    throw CancellationError()
                } catch let domainError as DomainError {
                    summaryErrors[worktree.worktreeId] = domainError.userMessage
                    if case .unauthenticated = domainError {
                        summariesByWorktreeId = summaries
                        summaryErrorsByWorktreeId = summaryErrors
                        await connectionViewModel.handleAuthorizationFailureIfNeeded(domainError)
                        return
                    }
                } catch {
                    summaryErrors[worktree.worktreeId] = error.localizedDescription
                }
            }
            summariesByWorktreeId = summaries
            summaryErrorsByWorktreeId = summaryErrors
        } catch is CancellationError {
            return
        } catch let domainError as DomainError {
            errorMessage = domainError.userMessage
            await connectionViewModel.handleAuthorizationFailureIfNeeded(domainError)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func toggleViewed(worktree: WorktreeDto, file: ChangedFileSummaryDto) async {
        guard let project else { return }
        guard !togglingPaths.contains(file.path) else { return }
        togglingPaths.insert(file.path)
        errorMessage = nil
        defer { togglingPaths.remove(file.path) }

        do {
            if file.isViewed {
                try await workspaceUseCase.unmarkFileViewed(
                    projectId: project.projectId,
                    worktreeId: worktree.worktreeId,
                    path: file.path
                )
            } else {
                try await workspaceUseCase.markFileViewed(
                    projectId: project.projectId,
                    worktreeId: worktree.worktreeId,
                    path: file.path
                )
            }
            applyViewedState(worktreeId: worktree.worktreeId, path: file.path, isViewed: !file.isViewed)
        } catch is CancellationError {
            return
        } catch let domainError as DomainError {
            errorMessage = domainError.userMessage
            await connectionViewModel.handleAuthorizationFailureIfNeeded(domainError)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func applyViewedState(worktreeId: String, path: String, isViewed: Bool) {
        guard let existing = summariesByWorktreeId[worktreeId] else { return }
        let updatedFiles = existing.files.map { item -> ChangedFileSummaryDto in
            guard item.path == path else { return item }
            return ChangedFileSummaryDto(
                path: item.path,
                oldPath: item.oldPath,
                kind: item.kind,
                isBinary: item.isBinary,
                isLarge: item.isLarge,
                addedLines: item.addedLines,
                removedLines: item.removedLines,
                isViewed: isViewed,
                changedSinceViewed: false
            )
        }
        let viewedCount = Int32(updatedFiles.filter(\.isViewed).count)
        summariesByWorktreeId[worktreeId] = ChangeSummaryDto(
            worktreeId: existing.worktreeId,
            fileCount: existing.fileCount,
            addedLines: existing.addedLines,
            removedLines: existing.removedLines,
            viewedCount: viewedCount,
            files: updatedFiles
        )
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
        } catch is CancellationError {
            return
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
        } catch is CancellationError {
            return
        } catch let domainError as DomainError {
            errorMessage = domainError.userMessage
            await connectionViewModel.handleAuthorizationFailureIfNeeded(domainError)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func makeFileDiffViewModel(
        worktree: WorktreeDto,
        files: [ChangedFileSummaryDto],
        initialIndex: Int
    ) -> FileDiffViewModel? {
        guard let project else { return nil }
        return FileDiffViewModel(
            project: project,
            worktree: worktree,
            files: files,
            initialIndex: initialIndex,
            workspaceUseCase: workspaceUseCase,
            connectionViewModel: connectionViewModel,
            onViewedChanged: { [weak self] path, isViewed in
                self?.applyViewedState(worktreeId: worktree.worktreeId, path: path, isViewed: isViewed)
            }
        )
    }
}
