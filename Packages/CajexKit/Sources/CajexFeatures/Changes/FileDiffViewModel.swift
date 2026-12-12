import Foundation
import Observation
import CajexDomain
import CajexApplication

/// Drives the mobile Unified Diff Viewer (`FileDiffView`), loading real hunks via `ChangeService/GetFileChange`
/// and toggling `MarkViewed` / `UnmarkViewed` with prev/next file navigation.
@MainActor
@Observable
public final class FileDiffViewModel {
    public private(set) var files: [ChangedFileSummaryDto]
    public private(set) var currentIndex: Int
    public private(set) var fileChange: FileChangeDto?
    public private(set) var isLoading: Bool = false
    public private(set) var isTogglingViewed: Bool = false
    public private(set) var errorMessage: String?

    public let project: ProjectDto
    public let worktree: WorktreeDto

    private let workspaceUseCase: ProjectWorkspaceUseCase
    private let connectionViewModel: ConnectionViewModel
    private let onViewedChanged: (String, Bool) -> Void

    public init(
        project: ProjectDto,
        worktree: WorktreeDto,
        files: [ChangedFileSummaryDto],
        initialIndex: Int,
        workspaceUseCase: ProjectWorkspaceUseCase,
        connectionViewModel: ConnectionViewModel,
        onViewedChanged: @escaping (String, Bool) -> Void
    ) {
        self.project = project
        self.worktree = worktree
        self.files = files
        self.currentIndex = files.isEmpty ? 0 : min(max(0, initialIndex), files.count - 1)
        self.workspaceUseCase = workspaceUseCase
        self.connectionViewModel = connectionViewModel
        self.onViewedChanged = onViewedChanged
    }

    public var currentFile: ChangedFileSummaryDto? {
        guard files.indices.contains(currentIndex) else { return nil }
        return files[currentIndex]
    }

    public var canGoPrevious: Bool {
        currentIndex > 0
    }

    public var canGoNext: Bool {
        currentIndex < files.count - 1
    }

    public func loadCurrentDiff(includeLarge: Bool = false) async {
        guard let file = currentFile else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let loaded = try await workspaceUseCase.loadFileChange(
                projectId: project.projectId,
                worktreeId: worktree.worktreeId,
                path: file.path,
                includeLarge: includeLarge
            )
            fileChange = loaded
            files[currentIndex] = loaded.file
        } catch let domainError as DomainError {
            errorMessage = domainError.userMessage
            await connectionViewModel.handleAuthorizationFailureIfNeeded(domainError)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func toggleViewed() async {
        guard let file = currentFile, !isTogglingViewed else { return }
        isTogglingViewed = true
        errorMessage = nil
        defer { isTogglingViewed = false }

        let nextViewed = !file.isViewed
        do {
            if nextViewed {
                try await workspaceUseCase.markFileViewed(
                    projectId: project.projectId,
                    worktreeId: worktree.worktreeId,
                    path: file.path
                )
            } else {
                try await workspaceUseCase.unmarkFileViewed(
                    projectId: project.projectId,
                    worktreeId: worktree.worktreeId,
                    path: file.path
                )
            }
            let updatedFile = ChangedFileSummaryDto(
                path: file.path,
                oldPath: file.oldPath,
                kind: file.kind,
                isBinary: file.isBinary,
                isLarge: file.isLarge,
                addedLines: file.addedLines,
                removedLines: file.removedLines,
                isViewed: nextViewed,
                changedSinceViewed: false
            )
            files[currentIndex] = updatedFile
            if let existing = fileChange {
                fileChange = FileChangeDto(
                    file: updatedFile,
                    sections: existing.sections,
                    linesWithheld: existing.linesWithheld
                )
            }
            onViewedChanged(file.path, nextViewed)
        } catch let domainError as DomainError {
            errorMessage = domainError.userMessage
            await connectionViewModel.handleAuthorizationFailureIfNeeded(domainError)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func goToPrevious() async {
        guard canGoPrevious else { return }
        currentIndex -= 1
        fileChange = nil
        await loadCurrentDiff()
    }

    public func goToNext() async {
        guard canGoNext else { return }
        currentIndex += 1
        fileChange = nil
        await loadCurrentDiff()
    }
}
