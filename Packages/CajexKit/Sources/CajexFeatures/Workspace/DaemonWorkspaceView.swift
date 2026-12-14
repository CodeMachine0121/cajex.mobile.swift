import SwiftUI
import CajexDomain

/// Tier 2 — Daemon Workspace: compact header (project title opens the project switcher, server line opens the
/// server switcher, one command button), a frozen banner when relevant, and 3 tabs (Agents, Review, Projects).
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
    private let pendingDeepLink: AppDeepLinkVo?
    private let onConsumeDeepLink: () -> Void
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
    @State private var showingOpenBoardAlert = false
    @State private var newBoardName = ""
    @State private var pendingCloseBoard: BoardTabVo?
    @State private var suppressNextProjectReset = false
    @State private var addConnectionSheet: AddConnectionPresentation?
    @State private var showingStopDaemonStepOne = false
    @State private var showingStopDaemonFinalAlert = false

    public init(
        connectionViewModel: ConnectionViewModel,
        projectsViewModel: ProjectsViewModel,
        agentsViewModel: AgentsViewModel,
        changesViewModel: ChangesViewModel,
        addConnectionViewModelFactory: @escaping () -> AddConnectionViewModel,
        pendingDeepLink: AppDeepLinkVo? = nil,
        onConsumeDeepLink: @escaping () -> Void = {},
        onReturnToHub: @escaping () -> Void
    ) {
        self.connectionViewModel = connectionViewModel
        self.projectsViewModel = projectsViewModel
        self.agentsViewModel = agentsViewModel
        self.changesViewModel = changesViewModel
        self.addConnectionViewModelFactory = addConnectionViewModelFactory
        self.pendingDeepLink = pendingDeepLink
        self.onConsumeDeepLink = onConsumeDeepLink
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
                    .navigationTitle("專案")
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
            await handlePendingDeepLinkIfReady()
        }
        .task(id: pendingDeepLink) {
            await handlePendingDeepLinkIfReady()
        }
        .onChange(of: connectionViewModel.activeConnection?.connectionId) { _, _ in
            resetNavigationPaths()
        }
        .onChange(of: projectsViewModel.activeProject?.projectId) { _, _ in
            if suppressNextProjectReset {
                suppressNextProjectReset = false
                return
            }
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
                activeProjectName: projectsViewModel.activeProject?.name,
                canStartAgent: agentsViewModel.canStartAgent(in: projectsViewModel.activeProject),
                canCloseBoard: agentsViewModel.canCloseShownBoard,
                isCurrentProjectFrozen: isCurrentProjectFrozen,
                onSelect: handleCommand,
                onDismiss: { showingCommandSheet = false }
            )
        }
        .sheet(isPresented: $showingStartAgentSheet) {
            if let project = projectsViewModel.activeProject, agentsViewModel.canStartAgent(in: project) {
                StartAgentView(viewModel: agentsViewModel.makeStartAgentViewModel(for: project)) {
                    showingStartAgentSheet = false
                    selectedTab = .agents
                }
            }
        }
        .sheet(item: $addConnectionSheet) { presentation in
            AddConnectionView(viewModel: presentation.viewModel) {
                addConnectionSheet = nil
            }
        }
        .confirmationDialog(
            "停止遠端 Daemon？（1/2）",
            isPresented: $showingStopDaemonStepOne,
            titleVisibility: .visible
        ) {
            Button("繼續", role: .destructive) {
                showingStopDaemonFinalAlert = true
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("所有執行中的 Agents 會中斷，需在主機本機重新啟動。")
        }
        .alert("立即停止 Daemon？（2/2）", isPresented: $showingStopDaemonFinalAlert) {
            Button("停止", role: .destructive) {
                Task {
                    await connectionViewModel.stopRemoteDaemon()
                    onReturnToHub()
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text(connectionViewModel.activeConnection?.host ?? "目前主機")
        }
        .alert("開啟 Board", isPresented: $showingOpenBoardAlert) {
            TextField("例如：search", text: $newBoardName)
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
                .autocorrectionDisabled()
            Button("開啟") {
                let candidate = newBoardName
                newBoardName = ""
                Task {
                    if await agentsViewModel.openBoard(name: candidate) != nil {
                        selectedTab = .agents
                    }
                }
            }
            Button("取消", role: .cancel) {
                newBoardName = ""
            }
        } message: {
            Text("輸入新 Board 的名稱（不可包含 /、\\、. 或 ..）。")
        }
        .confirmationDialog(
            pendingCloseBoard.map { "確定要關閉 Board「\($0.name)」？" } ?? "確定要關閉 Board？",
            isPresented: Binding(
                get: { pendingCloseBoard != nil },
                set: { if !$0 { pendingCloseBoard = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let target = pendingCloseBoard, !target.isMain {
                Button("確定關閉 \(target.name)", role: .destructive) {
                    pendingCloseBoard = nil
                    Task { await agentsViewModel.closeBoard(boardId: target.boardId) }
                }
            }
            Button("取消", role: .cancel) {
                pendingCloseBoard = nil
            }
        } message: {
            if let target = pendingCloseBoard {
                let liveCount = agentsViewModel.liveAgentCount(on: target.boardId)
                let queuedCount = agentsViewModel.queuedAgentCount(on: target.boardId)
                if liveCount > 0 && queuedCount > 0 {
                    Text("將停止 \(liveCount) 個執行中的 Agent，並取消 \(queuedCount) 個排隊中的 Agent。")
                } else if liveCount > 0 {
                    Text("將停止 \(liveCount) 個執行中的 Agent。")
                } else if queuedCount > 0 {
                    Text("將取消 \(queuedCount) 個排隊中的 Agent。")
                } else {
                    Text("此 Board 目前沒有執行中或排隊中的 Agent。")
                }
            }
        }
    }

    private var persistentContextBar: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Button {
                    showingProjectSwitcher = true
                } label: {
                    HStack(spacing: 6) {
                        Text(projectsViewModel.activeProject?.name ?? (projectsViewModel.isLoading ? "載入中…" : "選擇專案"))
                            .font(.title3.weight(.bold))
                            .foregroundStyle(palette.textPrimary)
                            .lineLimit(1)
                        if isCurrentProjectFrozen {
                            Image(systemName: "snowflake")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(palette.violet)
                                .accessibilityLabel("已凍結")
                        }
                        Image(systemName: "chevron.down")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(palette.textMuted)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("切換專案")

                Button {
                    showingServerSwitcher = true
                } label: {
                    HStack(spacing: 6) {
                        CajexStatusDotView(
                            color: connectionViewModel.status.isAuthenticated ? palette.emerald : palette.amber,
                            size: 6
                        )
                        Text(connectionViewModel.activeConnection?.host ?? "未選擇主機")
                            .font(.subheadline)
                            .foregroundStyle(palette.textSecondary)
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(palette.textMuted)
                    }
                    .frame(minHeight: 28)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("切換主機")
            }

            Spacer(minLength: 8)

            Button {
                showingCommandSheet = true
            } label: {
                Image(systemName: "command")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(palette.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(palette.surface)
                    .overlay {
                        Circle().stroke(palette.borderHairline, lineWidth: 1)
                    }
                    .clipShape(Circle())
            }
            .accessibilityLabel("指令")
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 10)
        .background(palette.barBackground)
        .overlay(alignment: .bottom) {
            Rectangle().fill(palette.borderHairline).frame(height: 1)
        }
    }

    private func frozenBanner(project: ProjectDto) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "snowflake")
                .foregroundStyle(palette.violet)
            Text("專案已凍結")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.violet)
            Spacer()
            Button {
                Task { await agentsViewModel.thawProject(projectId: project.projectId) }
            } label: {
                Text("解除凍結")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(palette.violet)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 32)
                    .background(palette.violet.opacity(0.18))
                    .overlay {
                        Capsule().stroke(palette.violetBorder, lineWidth: 1)
                    }
                    .clipShape(Capsule())
            }
            .disabled(agentsViewModel.isMutating)
        }
        .padding(.horizontal, 16)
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
        agentsViewModel.totalRunningAgentsCount
    }

    private func handlePendingDeepLinkIfReady() async {
        guard connectionViewModel.status.isAuthenticated,
              case .agent(let agentId) = pendingDeepLink
        else {
            return
        }
        onConsumeDeepLink()

        guard let targetAgent = await agentsViewModel.openAgent(agentId: agentId) else {
            return
        }
        if !targetAgent.projectId.isEmpty && projectsViewModel.activeProject?.projectId != targetAgent.projectId {
            suppressNextProjectReset = true
            lastSyncedScopeKey = "\(connectionViewModel.reconnectEpoch)-\(targetAgent.projectId)"
            projectsViewModel.selectProject(projectId: targetAgent.projectId)
            await changesViewModel.setProject(projectsViewModel.activeProject)
        }
        agentsViewModel.selectBoard(for: targetAgent)
        selectedTab = .agents
        agentsPath = NavigationPath([targetAgent])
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
        case .openBoard:
            newBoardName = ""
            showingOpenBoardAlert = true
        case .closeBoard:
            if agentsViewModel.canCloseShownBoard,
               let activeTab = agentsViewModel.boardTabs.first(where: \.isShown) {
                pendingCloseBoard = activeTab
            }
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
