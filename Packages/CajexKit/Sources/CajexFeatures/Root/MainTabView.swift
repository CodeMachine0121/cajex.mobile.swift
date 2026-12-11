import SwiftUI
import CajexDomain

/// Root mobile shell combining the persistent 4-state Tailscale connection banner, main tabs,
/// and automatic foreground-resume reconnection (`scenePhase`).
public struct MainTabView: View {
    @Environment(\.scenePhase) private var scenePhase

    private let connectionViewModel: ConnectionViewModel
    private let addConnectionViewModelFactory: () -> AddConnectionViewModel
    private let projectsViewModel: ProjectsViewModel
    private let allAgentsViewModel: AgentsViewModel
    private let agentsViewModelFactory: (ProjectDto) -> AgentsViewModel
    private let changesViewModelFactory: (ProjectDto) -> ChangesViewModel

    @State private var hasBeenInBackground = false
    @State private var selectedTab: Tab = .connections

    private enum Tab: Hashable {
        case projects
        case agents
        case connections
    }

    public init(
        connectionViewModel: ConnectionViewModel,
        addConnectionViewModelFactory: @escaping () -> AddConnectionViewModel,
        projectsViewModel: ProjectsViewModel,
        allAgentsViewModel: AgentsViewModel,
        agentsViewModelFactory: @escaping (ProjectDto) -> AgentsViewModel,
        changesViewModelFactory: @escaping (ProjectDto) -> ChangesViewModel
    ) {
        self.connectionViewModel = connectionViewModel
        self.addConnectionViewModelFactory = addConnectionViewModelFactory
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

            TabView(selection: $selectedTab) {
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
                .tag(Tab.projects)

                NavigationStack {
                    AgentsListView(
                        viewModel: allAgentsViewModel,
                        connectionViewModel: connectionViewModel
                    )
                }
                .tabItem {
                    Label("Agents", systemImage: "cpu")
                }
                .tag(Tab.agents)

                NavigationStack {
                    ConnectionsHomeView(
                        viewModel: connectionViewModel,
                        addConnectionViewModelFactory: addConnectionViewModelFactory,
                        onPaired: { selectedTab = .projects }
                    )
                }
                .tabItem {
                    Label("連線", systemImage: "network")
                }
                .tag(Tab.connections)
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
