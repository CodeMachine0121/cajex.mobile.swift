import SwiftUI
import CajexDomain

public struct ProjectsListView: View {
    private let viewModel: ProjectsViewModel
    private let connectionViewModel: ConnectionViewModel
    private let agentsViewModelFactory: (ProjectDto) -> AgentsViewModel
    private let changesViewModelFactory: (ProjectDto) -> ChangesViewModel

    public init(
        viewModel: ProjectsViewModel,
        connectionViewModel: ConnectionViewModel,
        agentsViewModelFactory: @escaping (ProjectDto) -> AgentsViewModel,
        changesViewModelFactory: @escaping (ProjectDto) -> ChangesViewModel
    ) {
        self.viewModel = viewModel
        self.connectionViewModel = connectionViewModel
        self.agentsViewModelFactory = agentsViewModelFactory
        self.changesViewModelFactory = changesViewModelFactory
    }

    public var body: some View {
        List {
            if let errorMessage = viewModel.errorMessage {
                Text(errorMessage)
                    .foregroundStyle(.red)
                    .font(.callout)
            }

            if !connectionViewModel.status.isAuthenticated {
                ContentUnavailableView(
                    "尚未完成遠端配對",
                    systemImage: "lock.shield",
                    description: Text("請先前往「連線與配對」完成一次性配對後檢視本機專案。")
                )
            } else if viewModel.projects.isEmpty && !viewModel.isLoading {
                ContentUnavailableView(
                    "目前沒有已註冊專案",
                    systemImage: "folder",
                    description: Text("可於本機使用 `cajex project add <folder>` 註冊專案。")
                )
            } else {
                ForEach(viewModel.projects) { project in
                    NavigationLink {
                        ProjectDetailView(
                            project: project,
                            agentsViewModel: agentsViewModelFactory(project),
                            changesViewModel: changesViewModelFactory(project),
                            connectionViewModel: connectionViewModel
                        )
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(project.name)
                                    .font(.headline)
                                Spacer()
                                Text(project.isOpen ? "開啟中" : "已關閉")
                                    .font(.caption.weight(.medium))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 2)
                                    .background(project.isOpen ? Color.green.opacity(0.16) : Color.secondary.opacity(0.16))
                                    .foregroundStyle(project.isOpen ? .green : .secondary)
                                    .clipShape(Capsule())
                            }
                            if !project.currentBranch.isEmpty {
                                Label(project.currentBranch, systemImage: "arrow.triangle.branch")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Text(project.rootPath)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
        .navigationTitle("專案")
        .refreshable {
            await viewModel.reload()
        }
        .task(id: connectionViewModel.reconnectEpoch) {
            await viewModel.reload()
        }
    }
}

private struct ProjectDetailView: View {
    let project: ProjectDto
    let agentsViewModel: AgentsViewModel
    let changesViewModel: ChangesViewModel
    let connectionViewModel: ConnectionViewModel

    @State private var selectedSection = 0

    var body: some View {
        VStack(spacing: 0) {
            Picker("檢視項目", selection: $selectedSection) {
                Text("Agents").tag(0)
                Text("精簡變更摘要").tag(1)
            }
            .pickerStyle(.segmented)
            .padding()

            if selectedSection == 0 {
                AgentsListView(
                    viewModel: agentsViewModel,
                    connectionViewModel: connectionViewModel,
                    scopedProject: project
                )
            } else {
                ChangesSummaryView(
                    viewModel: changesViewModel,
                    connectionViewModel: connectionViewModel
                )
            }
        }
        .navigationTitle(project.name)
    }
}
