import SwiftUI
import CajexDomain

/// Two-tier root shell for Cajex Mobile:
/// - Tier 1: Multi-Daemon Server Hub (`ConnectionsHomeView`)
/// - Tier 2: Active Daemon Workspace (`DaemonWorkspaceView`)
/// Also handles automatic foreground-resume reconnection (`scenePhase`).
public struct MainTabView: View {
    @Environment(\.scenePhase) private var scenePhase

    private let connectionViewModel: ConnectionViewModel
    private let addConnectionViewModelFactory: () -> AddConnectionViewModel
    private let projectsViewModel: ProjectsViewModel
    private let agentsViewModel: AgentsViewModel
    private let changesViewModel: ChangesViewModel
    private let palette = CajexPalette()

    @State private var isInWorkspace = false
    @State private var hasBeenInBackground = false

    public init(
        connectionViewModel: ConnectionViewModel,
        addConnectionViewModelFactory: @escaping () -> AddConnectionViewModel,
        projectsViewModel: ProjectsViewModel,
        agentsViewModel: AgentsViewModel,
        changesViewModel: ChangesViewModel
    ) {
        self.connectionViewModel = connectionViewModel
        self.addConnectionViewModelFactory = addConnectionViewModelFactory
        self.projectsViewModel = projectsViewModel
        self.agentsViewModel = agentsViewModel
        self.changesViewModel = changesViewModel
    }

    public var body: some View {
        Group {
            if isInWorkspace, let activeConnection = connectionViewModel.activeConnection {
                DaemonWorkspaceView(
                    connectionViewModel: connectionViewModel,
                    projectsViewModel: projectsViewModel,
                    agentsViewModel: agentsViewModel,
                    changesViewModel: changesViewModel,
                    addConnectionViewModelFactory: addConnectionViewModelFactory,
                    onReturnToHub: {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            isInWorkspace = false
                        }
                    }
                )
                .id(activeConnection.connectionId)
            } else {
                NavigationStack {
                    ConnectionsHomeView(
                        viewModel: connectionViewModel,
                        addConnectionViewModelFactory: addConnectionViewModelFactory,
                        onEnterWorkspace: {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                isInWorkspace = true
                            }
                        }
                    )
                    #if os(iOS)
                    .toolbar(.hidden, for: .navigationBar)
                    #endif
                }
            }
        }
        .preferredColorScheme(.dark)
        .tint(palette.amber)
        .task {
            await connectionViewModel.startMonitoringAndConnect()
        }
        .onChange(of: connectionViewModel.status) { _, nextStatus in
            switch nextStatus {
            case .disconnected, .unpaired:
                isInWorkspace = false
            case .connectedAuthenticated, .reconnecting, .tailscaleUnavailable:
                break
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            switch newPhase {
            case .background:
                hasBeenInBackground = true
                Task {
                    await connectionViewModel.handleEnteredBackground()
                }
            case .active:
                if hasBeenInBackground {
                    hasBeenInBackground = false
                    Task {
                        await connectionViewModel.handleReturnToForeground(
                            detail: "App 返回前景，正在重建 Tailscale 連線與串流..."
                        )
                    }
                }
            default:
                break
            }
        }
    }
}
