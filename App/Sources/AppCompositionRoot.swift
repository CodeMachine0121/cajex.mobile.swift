import Foundation
#if canImport(UIKit)
import UIKit
#endif
import CajexDomain
import CajexApplication
import CajexInfrastructure
import CajexFeatures

/// Composition Root: the single place in the iOS app that knows concrete Infrastructure implementations
/// and wires Infrastructure -> Application UseCases -> SwiftUI Features.
@MainActor
public final class AppCompositionRoot {
    public let connectionViewModel: ConnectionViewModel
    public let projectsViewModel: ProjectsViewModel
    public let allAgentsViewModel: AgentsViewModel

    private let agentUseCase: AgentControlUseCase
    private let workspaceUseCase: ProjectWorkspaceUseCase

    public init() {
        let remoteProxy = ConnectDaemonProxy()
        let credentialRepository = KeychainCredentialRepository()
        let networkPathProxy = SystemNetworkPathProxy()
        let clockProxy = SystemClockProxy()

        let connectionUseCase = ConnectionUseCase(
            remoteProxy: remoteProxy,
            credentialRepository: credentialRepository,
            clockProxy: clockProxy
        )
        let workspaceUseCase = ProjectWorkspaceUseCase(
            connectionUseCase: connectionUseCase,
            remoteProxy: remoteProxy
        )
        let agentUseCase = AgentControlUseCase(
            connectionUseCase: connectionUseCase,
            remoteProxy: remoteProxy
        )

        #if canImport(UIKit)
        let defaultName = UIDevice.current.name
        #else
        let defaultName = "iPhone"
        #endif

        let connectionVM = ConnectionViewModel(
            connectionUseCase: connectionUseCase,
            workspaceUseCase: workspaceUseCase,
            networkPathProxy: networkPathProxy,
            defaultDeviceName: defaultName
        )

        self.agentUseCase = agentUseCase
        self.workspaceUseCase = workspaceUseCase
        self.connectionViewModel = connectionVM
        self.projectsViewModel = ProjectsViewModel(
            workspaceUseCase: workspaceUseCase,
            connectionViewModel: connectionVM
        )
        self.allAgentsViewModel = AgentsViewModel(
            agentUseCase: agentUseCase,
            connectionViewModel: connectionVM
        )
    }

    public func makeAgentsViewModel(for project: ProjectDto) -> AgentsViewModel {
        AgentsViewModel(
            agentUseCase: agentUseCase,
            connectionViewModel: connectionViewModel,
            scopedProjectId: project.projectId
        )
    }

    public func makeChangesViewModel(for project: ProjectDto) -> ChangesViewModel {
        ChangesViewModel(
            project: project,
            workspaceUseCase: workspaceUseCase,
            connectionViewModel: connectionViewModel
        )
    }
}
