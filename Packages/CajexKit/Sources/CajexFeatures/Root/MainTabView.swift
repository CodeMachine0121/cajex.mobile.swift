import SwiftUI
import CajexDomain

/// Root mobile shell combining the persistent 4-state Tailscale connection banner, main tabs,
/// and automatic foreground-resume reconnection (`scenePhase`).
public struct MainTabView: View {
    @Environment(\.scenePhase) private var scenePhase

    private let connectionViewModel: ConnectionViewModel
    private let projectsViewModel: ProjectsViewModel
    private let allAgentsViewModel: AgentsViewModel
    private let agentsViewModelFactory: (ProjectDto) -> AgentsViewModel
    private let changesViewModelFactory: (ProjectDto) -> ChangesViewModel

    @State private var hasBeenInBackground = false

    public init(
        connectionViewModel: ConnectionViewModel,
        projectsViewModel: ProjectsViewModel,
        allAgentsViewModel: AgentsViewModel,
        agentsViewModelFactory: @escaping (ProjectDto) -> AgentsViewModel,
        changesViewModelFactory: @escaping (ProjectDto) -> ChangesViewModel
    ) {
        self.connectionViewModel = connectionViewModel
        self.projectsViewModel = projectsViewModel
        self.allAgentsViewModel = allAgentsViewModel
        self.agentsViewModelFactory = agentsViewModelFactory
        self.changesViewModelFactory = changesViewModelFactory
    }

    public var body: some View {
        VStack(spacing: 0) {
            ConnectionStatusBanner(status: connectionViewModel.status) {
                Task {
                    await connectionViewModel.refreshConnection(markReconnecting: true, reason: "手動重新檢查連線...")
                }
            }
            Divider()

            TabView {
                NavigationStack {
                    ProjectsListView(
                        viewModel: projectsViewModel,
                        connectionViewModel: connectionViewModel,
                        agentsViewModelFactory: agentsViewModelFactory,
                        changesViewModelFactory: changesViewModelFactory
                    )
                }
                .tabItem {
                    Label("專案", systemImage: "folder.fill")
                }

                NavigationStack {
                    AgentsListView(
                        viewModel: allAgentsViewModel,
                        connectionViewModel: connectionViewModel
                    )
                }
                .tabItem {
                    Label("Agents", systemImage: "cpu")
                }

                NavigationStack {
                    PairingView(viewModel: connectionViewModel)
                }
                .tabItem {
                    Label("連線與配對", systemImage: "network")
                }
            }
        }
        .task {
            await connectionViewModel.startMonitoringAndConnect()
        }
        .onChange(of: scenePhase) { _, newPhase in
            switch newPhase {
            case .background:
                hasBeenInBackground = true
            case .active:
                if hasBeenInBackground {
                    hasBeenInBackground = false
                    Task {
                        await connectionViewModel.handleForegroundOrNetworkResume(
                            detail: "App 返回前景，正在重建串流與同步最新狀態..."
                        )
                    }
                }
            default:
                break
            }
        }
    }
}
