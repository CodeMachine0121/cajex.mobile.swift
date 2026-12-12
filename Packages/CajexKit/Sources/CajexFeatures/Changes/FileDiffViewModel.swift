import Foundation
import Observation
import CajexDomain
import CajexApplication

/// Drives the mobile Unified Diff Viewer (`FileDiffView`), loading real hunks via `ChangeService/GetFileChange`
/// and toggling `MarkViewed` / `UnmarkViewed` with prev/next file navigation. Read-only with respect to the
/// repository: no operation here changes worktree or branch state.
@MainActor
@Observable
public final class FileDiffViewModel {
    public private(set) var files: [ChangedFileSummaryDto]
    public private(set) var currentIndex: Int
    public private(set) var fileChange: FileChangeDto?
    public private(set) var isLoading: Bool = false
    public private(set) var isTogglingViewed: Bool = false
    public private(set) var errorMessage: String?
    /// Reader-only display preferences; they never touch the repository or the Daemon.
    public private(set) var isLineWrapEnabled: Bool = false
    public private(set) var fontSizeStep: Int = 0

    /// Allowed range for `fontSizeStep`, in points added to the Dynamic Type–scaled base code size.
    public let fontSizeStepRange: ClosedRange<Int> = -3...8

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

    public var canIncreaseFontSize: Bool {
        fontSizeStep < fontSizeStepRange.upperBound
    }

    public var canDecreaseFontSize: Bool {
        fontSizeStep > fontSizeStepRange.lowerBound
    }

    public func toggleLineWrap() {
        isLineWrapEnabled.toggle()
    }

    public func increaseFontSize() {
        guard canIncreaseFontSize else { return }
        fontSizeStep += 1
    }

    public func decreaseFontSize() {
        guard canDecreaseFontSize else { return }
        fontSizeStep -= 1
    }

    public func resetFontSize() {
        fontSizeStep = 0
    }

    public var canGoPrevious: Bool {
        currentIndex > 0
    }

    public var canGoNext: Bool {
        currentIndex < files.count - 1
    }

    public func loadCurrentDiff(includeLarge: Bool = false) async {
        guard let file = currentFile else { return }
        let targetIndex = currentIndex
        let targetPath = file.path

        isLoading = true
        errorMessage = nil
        defer {
            if currentIndex == targetIndex && currentFile?.path == targetPath {
                isLoading = false
            }
        }

        do {
            let loaded = try await workspaceUseCase.loadFileChange(
                projectId: project.projectId,
                worktreeId: worktree.worktreeId,
                path: targetPath,
                includeLarge: includeLarge
            )
            guard !Task.isCancelled,
                  currentIndex == targetIndex,
                  currentFile?.path == targetPath else {
                return
            }
            fileChange = loaded
            files[targetIndex] = loaded.file
        } catch is CancellationError {
            return
        } catch let domainError as DomainError {
            guard !Task.isCancelled,
                  currentIndex == targetIndex,
                  currentFile?.path == targetPath else {
                return
            }
            errorMessage = domainError.userMessage
            await connectionViewModel.handleAuthorizationFailureIfNeeded(domainError)
        } catch {
            guard !Task.isCancelled,
                  currentIndex == targetIndex,
                  currentFile?.path == targetPath else {
                return
            }
            errorMessage = error.localizedDescription
        }
    }

    public func toggleViewed() async {
        guard let file = currentFile, !isTogglingViewed else { return }
        let targetIndex = currentIndex
        let targetPath = file.path
        isTogglingViewed = true
        errorMessage = nil
        defer { isTogglingViewed = false }

        let nextViewed = !file.isViewed
        do {
            if nextViewed {
                try await workspaceUseCase.markFileViewed(
                    projectId: project.projectId,
                    worktreeId: worktree.worktreeId,
                    path: targetPath
                )
            } else {
                try await workspaceUseCase.unmarkFileViewed(
                    projectId: project.projectId,
                    worktreeId: worktree.worktreeId,
                    path: targetPath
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
            if files.indices.contains(targetIndex) && files[targetIndex].path == targetPath {
                files[targetIndex] = updatedFile
            }
            if currentIndex == targetIndex, currentFile?.path == targetPath, let existing = fileChange {
                fileChange = FileChangeDto(
                    file: updatedFile,
                    sections: existing.sections,
                    linesWithheld: existing.linesWithheld
                )
            }
            onViewedChanged(targetPath, nextViewed)
        } catch is CancellationError {
            return
        } catch let domainError as DomainError {
            errorMessage = domainError.userMessage
            await connectionViewModel.handleAuthorizationFailureIfNeeded(domainError)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func goToPrevious() {
        guard canGoPrevious else { return }
        currentIndex -= 1
        fileChange = nil
        errorMessage = nil
    }

    public func goToNext() {
        guard canGoNext else { return }
        currentIndex += 1
        fileChange = nil
        errorMessage = nil
    }
}
