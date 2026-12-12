import SwiftUI
import CajexDomain

/// Tier 2 — Daemon Workspace: Persistent top context bar (active server chip, project switcher pill, ⌘K quick command sheet),
/// contextual frozen banner, and 3 remote-allowed tabs (Agents, Review / Changes, Projects & Daemon).
public struct DaemonWorkspaceView: View {
    public enum WorkspaceTab: Hashable, Sendable {
        case agents
        case review
        case projects
    }

    private let connectionViewModel: ConnectionViewModel
    private let projectsViewModel: ProjectsViewModel
    private let agentsViewModel: AgentsViewModel
    private let changesViewModel: ChangesViewModel
    private let addConnectionViewModelFactory: () -> AddConnectionViewModel
    private let onReturnToHub: () -> Void
    private let palette = CajexPalette()

    private struct AddConnectionPresentation: Identifiable {
        let id = UUID()
        let viewModel: AddConnectionViewModel
    }

    @State private var selectedTab: WorkspaceTab = .agents
    @State private var agentsPath = NavigationPath()
    @State private var reviewPath = NavigationPath()
    @State private var projectsPath = NavigationPath()
    @State private var lastSyncedScopeKey: String?
    @State private var showingServerSwitcher = false
    @State private var showingProjectSwitcher = false
    @State private var showingCommandSheet = false
    @State private var showingStartAgentSheet = false
    @State private var addConnectionSheet: AddConnectionPresentation?
    @State private var showingStopDaemonStepOne = false
    @State private var showingStopDaemonFinalAlert = false

    public init(
        connectionViewModel: ConnectionViewModel,
        projectsViewModel: ProjectsViewModel,
        agentsViewModel: AgentsViewModel,
        changesViewModel: ChangesViewModel,
        addConnectionViewModelFactory: @escaping () -> AddConnectionViewModel,
        onReturnToHub: @escaping () -> Void
    ) {
        self.connectionViewModel = connectionViewModel
        self.projectsViewModel = projectsViewModel
        self.agentsViewModel = agentsViewModel
        self.changesViewModel = changesViewModel
        self.addConnectionViewModelFactory = addConnectionViewModelFactory
        self.onReturnToHub = onReturnToHub
    }

    public var body: some View {
        VStack(spacing: 0) {
            persistentContextBar

            if let activeProject = projectsViewModel.activeProject,
               agentsViewModel.isProjectFrozen(activeProject.projectId) {
                frozenBanner(project: activeProject)
            }

            if !connectionViewModel.status.isAuthenticated {
                ConnectionStatusBanner(status: connectionViewModel.status) {
                    Task { await connectionViewModel.reconnect() }
                }
            }

            TabView(selection: $selectedTab) {
                NavigationStack(path: $agentsPath) {
                    AgentsListView(
                        viewModel: agentsViewModel,
                        connectionViewModel: connectionViewModel,
                        scopedProject: projectsViewModel.activeProject
                    )
                    .navigationTitle("Agents")
                    #if os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar(.hidden, for: .navigationBar)
                    #endif
                }
                .tabItem {
                    Label("Agents", systemImage: "cpu")
                }
                .badge(runningAgentsCount)
                .tag(WorkspaceTab.agents)

                NavigationStack(path: $reviewPath) {
                    ChangesSummaryView(
                        viewModel: changesViewModel,
                        connectionViewModel: connectionViewModel
                    )
                    .navigationTitle("Review")
                    #if os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar(.hidden, for: .navigationBar)
                    #endif
                }
                .tabItem {
                    Label("Review", systemImage: "doc.text.magnifyingglass")
                }
                .badge(changesViewModel.totalUnviewedCount)
                .tag(WorkspaceTab.review)

                NavigationStack(path: $projectsPath) {
                    ProjectsListView(
                        viewModel: projectsViewModel,
                        agentsViewModel: agentsViewModel,
                        connectionViewModel: connectionViewModel,
                        onOpenServerSwitcher: { showingServerSwitcher = true },
                        onReturnToHub: onReturnToHub
                    )
                    .navigationTitle("專案與主機")
                    #if os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar(.hidden, for: .navigationBar)
                    #endif
                }
                .tabItem {
                    Label("專案", systemImage: "folder.fill")
                }
                .tag(WorkspaceTab.projects)
            }
            .tint(palette.amber)
        }
        .background(palette.canvas.ignoresSafeArea())
        .task(id: connectionViewModel.reconnectEpoch) {
            await syncWorkspace(force: false)
        }
        .onChange(of: connectionViewModel.activeConnection?.connectionId) { _, _ in
            resetNavigationPaths()
        }
        .onChange(of: projectsViewModel.activeProject?.projectId) { _, _ in
            resetNavigationPaths()
            Task {
                await syncActiveProjectScopedViews(force: false)
            }
        }
        .sheet(isPresented: $showingServerSwitcher) {
            ServerSwitcherSheet(
                connectionViewModel: connectionViewModel,
                onSelectServer: { connectionId in
                    showingServerSwitcher = false
                    Task {
                        let connected = await connectionViewModel.selectServer(connectionId: connectionId)
                        if !connected {
                            onReturnToHub()
                        }
                    }
                },
                onReturnToHub: {
                    showingServerSwitcher = false
                    onReturnToHub()
                },
                onAddNewServer: {
                    showingServerSwitcher = false
                    addConnectionSheet = AddConnectionPresentation(viewModel: addConnectionViewModelFactory())
                },
                onDismiss: {
                    showingServerSwitcher = false
                }
            )
        }
        .sheet(isPresented: $showingProjectSwitcher) {
            ProjectSwitcherSheet(
                projectsViewModel: projectsViewModel,
                agentsViewModel: agentsViewModel,
                onDismiss: { showingProjectSwitcher = false }
            )
        }
        .sheet(isPresented: $showingCommandSheet) {
            QuickCommandSheet(
                activeServerName: connectionViewModel.activeConnection?.host ?? "未選擇主機",
                activeProjectName: projectsViewModel.activeProject?.name,
                isCurrentProjectFrozen: isCurrentProjectFrozen,
                onSelect: handleCommand,
                onDismiss: { showingCommandSheet = false }
            )
        }
        .sheet(isPresented: $showingStartAgentSheet) {
            if let project = projectsViewModel.activeProject {
                StartAgentView(project: project) { name, program, permissionLevel, dir in
                    let started = await agentsViewModel.startAgent(
                        projectId: project.projectId,
                        name: name,
                        program: program,
                        permissionLevel: permissionLevel,
                        workingDirectory: dir
                    )
                    if started != nil {
                        showingStartAgentSheet = false
                        selectedTab = .agents
                        return nil
                    }
                    return agentsViewModel.errorMessage ?? "無法啟動 Agent，請檢查 Daemon 狀態後再試。"
                }
            }
        }
        .sheet(item: $addConnectionSheet) { presentation in
            AddConnectionView(viewModel: presentation.viewModel) {
                addConnectionSheet = nil
            }
        }
        .confirmationDialog(
            "高風險操作（步驟 1/2）：停止遠端 Cajex Daemon？",
            isPresented: $showingStopDaemonStepOne,
            titleVisibility: .visible
        ) {
            Button("繼續進行最終確認", role: .destructive) {
                showingStopDaemonFinalAlert = true
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("停止後此主機上所有執行中的 Agents 與遠端連線都會立即中斷，必須回到主機本機才能重新啟動 Daemon。")
        }
        .alert("最終確認（步驟 2/2）：立即停止 Daemon", isPresented: $showingStopDaemonFinalAlert) {
            Button("立即停止遠端 Daemon", role: .destructive) {
                Task {
                    await connectionViewModel.stopRemoteDaemon()
                    onReturnToHub()
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("確認要向 \(connectionViewModel.activeConnection?.host ?? "目前主機") 送出 StopDaemon 指令嗎？")
        }
    }

    private var persistentContextBar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Button {
                    showingServerSwitcher = true
                } label: {
                    HStack(spacing: 7) {
                        CajexStatusDotView(
                            color: connectionViewModel.status.isAuthenticated ? palette.emerald : palette.amber,
                            size: 7
                        )
                        Text(connectionViewModel.activeConnection?.host ?? "未選擇主機")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(palette.textPrimary)
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(palette.textMuted)
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background(palette.surface)
                    .overlay {
                        Capsule().stroke(palette.borderHairline, lineWidth: 1)
                    }
                    .clipShape(Capsule())
                }

                Spacer()

                Button {
                    Task { await syncWorkspace(force: true) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.textPrimary)
                        .frame(width: 32, height: 32)
                        .background(palette.surface)
                        .overlay {
                            Circle().stroke(palette.borderHairline, lineWidth: 1)
                        }
                        .clipShape(Circle())
                }
                .accessibilityLabel("重新同步")

                Button {
                    showingCommandSheet = true
                } label: {
                    Text("⌘K")
                        .font(.caption.monospaced().weight(.bold))
                        .foregroundStyle(palette.amber)
                        .padding(.horizontal, 11)
                        .frame(height: 32)
                        .background(palette.amberSoft)
                        .overlay {
                            Capsule().stroke(palette.amberBorder, lineWidth: 1)
                        }
                        .clipShape(Capsule())
                }
                .accessibilityLabel("快速指令面板")
            }

            Button {
                showingProjectSwitcher = true
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "folder.fill")
                        .font(.subheadline)
                        .foregroundStyle(palette.amber)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(projectsViewModel.activeProject?.name ?? (projectsViewModel.isLoading ? "載入專案中..." : "尚未選擇專案"))
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(palette.textPrimary)
                                .lineLimit(1)
                            if isCurrentProjectFrozen {
                                CajexPillView("❄ Frozen", foreground: palette.violet, background: palette.violetSoft)
                            }
                        }
                        if let project = projectsViewModel.activeProject {
                            HStack(spacing: 4) {
                                if !project.currentBranch.isEmpty {
                                    Text("⎇ \(project.currentBranch) ·")
                                }
                                Text(project.isOpen ? "開啟中" : "已關閉")
                            }
                            .font(.caption2.monospaced())
                            .foregroundStyle(palette.textSecondary)
                        }
                    }

                    Spacer()

                    Text("切換專案 ▾")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(palette.textMuted)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(palette.surface)
                .overlay {
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(palette.borderHairline, lineWidth: 1)
                }
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(palette.barBackground)
        .overlay(alignment: .bottom) {
            Rectangle().fill(palette.borderHairline).frame(height: 1)
        }
    }

    private func frozenBanner(project: ProjectDto) -> some View {
        HStack(spacing: 10) {
            Text("❄ 專案已凍結 — 新任務與自動排程暫停")
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.violet)
                .lineLimit(1)
            Spacer()
            Button {
                Task { await agentsViewModel.thawProject(projectId: project.projectId) }
            } label: {
                Text("解除凍結")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(palette.violet)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(palette.violet.opacity(0.18))
                    .overlay {
                        Capsule().stroke(palette.violetBorder, lineWidth: 1)
                    }
                    .clipShape(Capsule())
            }
            .disabled(agentsViewModel.isMutating)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(palette.violetSoft)
        .overlay(alignment: .bottom) {
            Rectangle().fill(palette.violetBorder).frame(height: 1)
        }
    }

    private var isCurrentProjectFrozen: Bool {
        guard let project = projectsViewModel.activeProject else { return false }
        return agentsViewModel.isProjectFrozen(project.projectId)
    }

    private var runningAgentsCount: Int {
        agentsViewModel.agents.filter { $0.status == .running || $0.status == .starting }.count
    }

    private func resetNavigationPaths() {
        agentsPath = NavigationPath()
        reviewPath = NavigationPath()
        projectsPath = NavigationPath()
    }

    private func syncWorkspace(force: Bool) async {
        await projectsViewModel.reload()
        await syncActiveProjectScopedViews(force: force)
    }

    private func syncActiveProjectScopedViews(force: Bool) async {
        let project = projectsViewModel.activeProject
        let scopeKey = "\(connectionViewModel.reconnectEpoch)-\(project?.projectId ?? "")"
        if !force && lastSyncedScopeKey == scopeKey {
            return
        }
        lastSyncedScopeKey = scopeKey
        await agentsViewModel.syncScope(projectId: project?.projectId ?? "")
        await changesViewModel.setProject(project)
    }

    private func handleCommand(_ action: QuickCommandSheet.CommandAction) {
        showingCommandSheet = false
        switch action {
        case .startAgent:
            showingStartAgentSheet = true
        case .switchProject:
            showingProjectSwitcher = true
        case .toggleFreezeCurrent:
            guard let project = projectsViewModel.activeProject else { return }
            Task {
                if agentsViewModel.isProjectFrozen(project.projectId) {
                    await agentsViewModel.thawProject(projectId: project.projectId)
                } else {
                    await agentsViewModel.freezeProject(projectId: project.projectId)
                }
            }
        case .freezeAll:
            Task { await agentsViewModel.freezeAllProjects() }
        case .thawAll:
            Task { await agentsViewModel.thawAllProjects() }
        case .goReview:
            selectedTab = .review
        case .switchServer:
            showingServerSwitcher = true
        case .returnToHub:
            onReturnToHub()
        case .refreshAll:
            Task { await syncWorkspace(force: true) }
        case .disconnect:
            Task {
                await connectionViewModel.disconnect()
                onReturnToHub()
            }
        case .stopDaemon:
            showingStopDaemonStepOne = true
        }
    }
}
