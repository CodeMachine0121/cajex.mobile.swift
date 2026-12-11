import Foundation
import Observation
import CajexDomain
import CajexApplication

@MainActor
@Observable
public final class ProjectsViewModel {
    public private(set) var projects: [ProjectDto] = []
    public private(set) var isLoading: Bool = false
    public private(set) var errorMessage: String?

    private let workspaceUseCase: ProjectWorkspaceUseCase
    private let connectionViewModel: ConnectionViewModel

    public init(workspaceUseCase: ProjectWorkspaceUseCase, connectionViewModel: ConnectionViewModel) {
        self.workspaceUseCase = workspaceUseCase
        self.connectionViewModel = connectionViewModel
    }

    public func reload() async {
        guard connectionViewModel.status.isAuthenticated else {
            projects = []
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            projects = try await workspaceUseCase.listProjects()
        } catch let domainError as DomainError {
            errorMessage = domainError.userMessage
            await connectionViewModel.handleAuthorizationFailureIfNeeded(domainError)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
