import Foundation
import Observation
import CajexDomain
import CajexApplication

@MainActor
@Observable
public final class ProjectsViewModel {
    public private(set) var projects: [ProjectDto] = []
    public private(set) var activeProjectId: String?
    public private(set) var isLoading: Bool = false
    public private(set) var isMutating: Bool = false
    public private(set) var errorMessage: String?
    public private(set) var feedbackMessage: String?

    private let workspaceUseCase: ProjectWorkspaceUseCase
    private let connectionViewModel: ConnectionViewModel

    public init(workspaceUseCase: ProjectWorkspaceUseCase, connectionViewModel: ConnectionViewModel) {
        self.workspaceUseCase = workspaceUseCase
        self.connectionViewModel = connectionViewModel
    }

    public var activeProject: ProjectDto? {
        if let activeProjectId, let match = projects.first(where: { $0.projectId == activeProjectId }) {
            return match
        }
        return projects.first(where: \.isOpen) ?? projects.first
    }

    public func selectProject(projectId: String) {
        activeProjectId = projectId
    }

    public func reload() async {
        guard connectionViewModel.status.isAuthenticated else {
            projects = []
            activeProjectId = nil
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let loaded = try await workspaceUseCase.listProjects()
            projects = loaded
            if let currentId = activeProjectId, loaded.contains(where: { $0.projectId == currentId }) {
                activeProjectId = currentId
            } else {
                activeProjectId = loaded.first(where: \.isOpen)?.projectId ?? loaded.first?.projectId
            }
        } catch is CancellationError {
            return
        } catch let domainError as DomainError {
            errorMessage = domainError.userMessage
            await connectionViewModel.handleAuthorizationFailureIfNeeded(domainError)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func openProject(projectId: String) async {
        isMutating = true
        errorMessage = nil
        feedbackMessage = nil
        defer { isMutating = false }

        do {
            let updated = try await workspaceUseCase.openProject(projectId: projectId)
            replaceProject(updated)
            activeProjectId = updated.projectId
            feedbackMessage = "已開啟專案 \(updated.name)"
        } catch is CancellationError {
            return
        } catch let domainError as DomainError {
            errorMessage = domainError.userMessage
            await connectionViewModel.handleAuthorizationFailureIfNeeded(domainError)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func closeProject(projectId: String) async {
        isMutating = true
        errorMessage = nil
        feedbackMessage = nil
        defer { isMutating = false }

        do {
            let updated = try await workspaceUseCase.closeProject(projectId: projectId)
            replaceProject(updated)
            feedbackMessage = "已關閉專案 \(updated.name)"
        } catch is CancellationError {
            return
        } catch let domainError as DomainError {
            errorMessage = domainError.userMessage
            await connectionViewModel.handleAuthorizationFailureIfNeeded(domainError)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func clearFeedback() {
        errorMessage = nil
        feedbackMessage = nil
    }

    private func replaceProject(_ updated: ProjectDto) {
        if let index = projects.firstIndex(where: { $0.projectId == updated.projectId }) {
            projects[index] = updated
        } else {
            projects.append(updated)
        }
    }
}
