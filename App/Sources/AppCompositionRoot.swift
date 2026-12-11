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

    private let connectionUseCase: ConnectionUseCase

    public init() {
        #if canImport(UIKit)
        let defaultName = UIDevice.current.name
        #else
        let defaultName = "iPhone"
        #endif

        // The embedded Tailscale node persists its identity under Application Support/tailscale_state.
        let tailscaleStateDirectory = URL.applicationSupportDirectory
            .appending(path: "tailscale_state", directoryHint: .isDirectory)
        let tailscaleNodeProxy = TailscaleNodeProxy(
            stateDirectoryURL: tailscaleStateDirectory,
            hostname: "cajex-ios-\(defaultName)"
        )
        let daemonProxy = DaemonProxy(tailscaleNodeProxy: tailscaleNodeProxy)
        let credentialRepository = CredentialRepository()
        let networkPathMonitor = NetworkPathMonitor()
        let clockProxy = SystemClockProxy()

        let connectionUseCase = ConnectionUseCase(
            daemonProxy: daemonProxy,
            credentialRepository: credentialRepository,
            clockProxy: clockProxy,
            tailscaleNodeProxy: tailscaleNodeProxy
        )
        let workspaceUseCase = ProjectWorkspaceUseCase(
            connectionUseCase: connectionUseCase,
            daemonProxy: daemonProxy
        )
        let agentUseCase = AgentControlUseCase(
            connectionUseCase: connectionUseCase,
            daemonProxy: daemonProxy
        )

        let connectionVM = ConnectionViewModel(
            connectionUseCase: connectionUseCase,
            workspaceUseCase: workspaceUseCase,
            tailscaleNodeUseCase: TailscaleNodeUseCase(tailscaleNodeProxy: tailscaleNodeProxy),
            networkPathMonitor: networkPathMonitor,
            defaultDeviceName: defaultName
        )

        self.connectionUseCase = connectionUseCase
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

    public func makeAddConnectionViewModel() -> AddConnectionViewModel {
        AddConnectionViewModel(
            connectionUseCase: connectionUseCase,
            connectionViewModel: connectionViewModel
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
