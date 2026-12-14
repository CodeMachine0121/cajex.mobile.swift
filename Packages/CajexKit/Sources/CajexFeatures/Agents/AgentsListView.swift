import SwiftUI
import CajexDomain

/// Tab 1 — Agents list with status filter pills, styled Agent cards, Start New Agent sheet,
/// and live streaming push detail.
public struct AgentsListView: View {
    private let viewModel: AgentsViewModel
    private let connectionViewModel: ConnectionViewModel
    private let scopedProject: ProjectDto?
    private let palette = CajexPalette()

    private struct StartAgentPresentation: Identifiable {
        let id = UUID()
        let viewModel: StartAgentViewModel
    }

    @State private var filter: AgentListFilterVo = .all
    @State private var showingEnded = false
    @State private var startAgentSheet: StartAgentPresentation?
    @State private var isPreparingStartSheet = false
    @State private var showingOpenBoardAlert = false
    @State private var newBoardName = ""
    @State private var pendingCloseBoard: BoardTabVo?
    @State private var pendingStopAgent: AgentDto?

    public init(
        viewModel: AgentsViewModel,
        connectionViewModel: ConnectionViewModel,
        scopedProject: ProjectDto? = nil
    ) {
        self.viewModel = viewModel
        self.connectionViewModel = connectionViewModel
        self.scopedProject = scopedProject
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let errorMessage = viewModel.errorMessage {
                    messageCard(errorMessage, isError: true)
                } else if let feedback = viewModel.feedbackMessage {
                    messageCard(feedback, isError: false)
                }

                if connectionViewModel.status.isAuthenticated && scopedProject != nil {
                    boardPickerBar
                }

                filterBar

                if let scopedProject,
                   connectionViewModel.status.isAuthenticated,
                   viewModel.canStartAgent(in: scopedProject) {
                    Button {
                        guard !isPreparingStartSheet else { return }
                        isPreparingStartSheet = true
                        Task {
                            defer { isPreparingStartSheet = false }
                            let startVM = await viewModel.prepareStartAgentViewModel(for: scopedProject)
                            startAgentSheet = StartAgentPresentation(viewModel: startVM)
                        }
                    } label: {
                        HStack(spacing: 6) {
                            if isPreparingStartSheet {
                                ProgressView().tint(palette.onAmber)
                            } else {
                                Image(systemName: "plus")
                            }
                            Text("啟動新 Agent（\(scopedProject.name)）")
                        }
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(palette.onAmber)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(palette.amber)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .disabled(viewModel.isMutating || isPreparingStartSheet)
                }

                if !connectionViewModel.status.isAuthenticated {
                    emptyCard(
                        icon: "lock.shield",
                        title: "尚未連線至 Daemon",
                        subtitle: "連線並完成驗證後即可檢視並操控遠端 Agents。"
                    )
                } else if viewModel.isLoading && viewModel.agents.isEmpty {
                    HStack {
                        Spacer()
                        ProgressView().tint(palette.amber)
                        Spacer()
                    }
                    .padding(.vertical, 36)
                } else if scopedProject != nil && viewModel.shownBoard == nil {
                    emptyCard(
                        icon: "rectangle.stack",
                        title: "尚無 Board",
                        subtitle: "點上方 + 開啟一個 Board，再在 Board 上啟動 Agent。"
                    )
                } else if filteredAgents.isEmpty && viewModel.endedAgents.isEmpty {
                    emptyCard(
                        icon: "cpu",
                        title: filter == .all ? "目前沒有 Agent" : "此分類下沒有 Agent",
                        subtitle: viewModel.canStartAgent(in: scopedProject)
                            ? "可切換篩選條件，或點擊上方按鈕在此專案啟動新 Agent。"
                            : "可切換篩選條件。專案開啟後才能啟動 Agent。"
                    )
                } else {
                    if filteredAgents.isEmpty {
                        Text(filter == .all ? "沒有進行中的 Agent" : "此分類下沒有 Agent")
                            .font(.caption)
                            .foregroundStyle(palette.textMuted)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 20)
                    }

                    LazyVStack(spacing: 10) {
                        ForEach(filteredAgents) { agent in
                            agentCard(agent)
                                .contextMenu {
                                    if agent.status.isLive {
                                        Button(role: .destructive) {
                                            pendingStopAgent = agent
                                        } label: {
                                            Label("停止 Agent", systemImage: "stop.circle")
                                        }
                                    }
                                }
                        }
                    }

                    if !viewModel.endedAgents.isEmpty {
                        endedSection
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(palette.canvas.ignoresSafeArea())
        .refreshable {
            await viewModel.reload()
        }
        .task {
            // Boards opened elsewhere (the desktop TUI, the CLI or an agent) show up whenever the list appears.
            await viewModel.reload()
        }
        .navigationDestination(for: AgentDto.self) { agent in
            AgentDetailView(
                viewModel: viewModel.makeDetailViewModel(for: agent),
                connectionViewModel: connectionViewModel
            )
        }
        .sheet(item: $startAgentSheet) { presentation in
            StartAgentView(viewModel: presentation.viewModel) {
                startAgentSheet = nil
            }
        }
        .confirmationDialog(
            "確定要停止執行中的 Agent？",
            isPresented: Binding(
                get: { pendingStopAgent != nil },
                set: { if !$0 { pendingStopAgent = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let target = pendingStopAgent {
                Button("確定停止 \(target.name.isEmpty ? target.agentId : target.name)", role: .destructive) {
                    pendingStopAgent = nil
                    Task { await viewModel.stopAgent(agentId: target.agentId) }
                }
            }
            Button("取消", role: .cancel) {
                pendingStopAgent = nil
            }
        } message: {
            Text("停止後該 Agent 的程序群組將會終止，未儲存的互動進度可能中斷。")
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
                Task { await viewModel.openBoard(name: candidate) }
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
            if let target = pendingCloseBoard {
                Button("確定關閉 \(target.name)", role: .destructive) {
                    pendingCloseBoard = nil
                    Task { await viewModel.closeBoard(boardId: target.boardId) }
                }
            }
            Button("取消", role: .cancel) {
                pendingCloseBoard = nil
            }
        } message: {
            if let target = pendingCloseBoard {
                Text(closeBoardMessage(for: target))
            }
        }
    }

    private var boardPickerBar: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(viewModel.boardTabs) { tab in
                        boardTabPill(tab)
                            .contextMenu {
                                Button(role: .destructive) {
                                    pendingCloseBoard = tab
                                } label: {
                                    Label("關閉 Board", systemImage: "xmark.circle")
                                }
                            }
                    }
                    if viewModel.boardTabs.isEmpty {
                        Text("尚無 Board，點 + 開啟")
                            .font(.caption)
                            .foregroundStyle(palette.textMuted)
                    }
                }
            }

            Button {
                newBoardName = ""
                showingOpenBoardAlert = true
            } label: {
                Image(systemName: "plus")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(palette.amber)
                    .frame(width: 30, height: 30)
                    .background(palette.amberSoft)
                    .overlay {
                        Circle().stroke(palette.amberBorder, lineWidth: 1)
                    }
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(viewModel.isMutating)
            .accessibilityLabel("開啟 Board")

            if viewModel.canCloseShownBoard, let activeTab = viewModel.boardTabs.first(where: \.isShown) {
                Button {
                    pendingCloseBoard = activeTab
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(palette.rose)
                        .frame(width: 30, height: 30)
                        .background(palette.roseSoft)
                        .overlay {
                            Circle().stroke(palette.roseBorder, lineWidth: 1)
                        }
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(viewModel.isMutating)
                .accessibilityLabel("關閉 Board")
            }
        }
    }

    private func boardTabPill(_ tab: BoardTabVo) -> some View {
        let foreground: Color
        let background: Color
        let border: Color
        if tab.isShown && tab.hasWarning {
            foreground = palette.textPrimary
            background = palette.rose
            border = palette.rose
        } else if tab.isShown {
            foreground = palette.onAmber
            background = palette.amber
            border = palette.amber
        } else if tab.hasWarning {
            foreground = palette.rose
            background = palette.roseSoft
            border = palette.roseBorder
        } else {
            foreground = palette.textSecondary
            background = palette.surface
            border = palette.borderHairline
        }

        return Button {
            viewModel.selectBoard(id: tab.boardId)
        } label: {
            HStack(spacing: 5) {
                if tab.hasWarning {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption2)
                }
                Text(tab.displayLabel)
                    .font(.caption.weight(tab.isShown ? .bold : .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(foreground)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(background)
            .overlay {
                Capsule().stroke(border, lineWidth: 1)
            }
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func closeBoardMessage(for tab: BoardTabVo) -> String {
        let liveCount = viewModel.liveAgentCount(on: tab.boardId)
        let queuedCount = viewModel.queuedAgentCount(on: tab.boardId)
        if liveCount > 0 && queuedCount > 0 {
            return "將停止 \(liveCount) 個執行中的 Agent，並取消 \(queuedCount) 個排隊中的 Agent。"
        }
        if liveCount > 0 {
            return "將停止 \(liveCount) 個執行中的 Agent。"
        }
        if queuedCount > 0 {
            return "將取消 \(queuedCount) 個排隊中的 Agent。"
        }
        return "此 Board 目前沒有執行中或排隊中的 Agent。"
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(AgentListFilterVo.allCases) { item in
                    let isSelected = filter == item
                    Button {
                        filter = item
                    } label: {
                        Text("\(item.displayLabel) (\(viewModel.activeAgents(matching: item).count))")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(isSelected ? palette.amber : palette.textSecondary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(isSelected ? palette.amberSoft : palette.surface)
                            .overlay {
                                Capsule().stroke(
                                    isSelected ? palette.amberBorder : palette.borderHairline,
                                    lineWidth: 1
                                )
                            }
                            .clipShape(Capsule())
                    }
                }
            }
        }
    }

    private var filteredAgents: [AgentDto] {
        viewModel.activeAgents(matching: filter)
    }

    /// Ended agents stay collapsed under one quiet row at the bottom of the list.
    private var endedSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { showingEnded.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.bold))
                        .rotationEffect(.degrees(showingEnded ? 90 : 0))
                    Text("已結束 (\(viewModel.endedAgents.count))")
                        .font(.caption.weight(.semibold))
                    Spacer()
                }
                .foregroundStyle(palette.textMuted)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(showingEnded ? "收合已結束的 Agent" : "顯示已結束的 Agent")

            if showingEnded {
                LazyVStack(spacing: 10) {
                    ForEach(viewModel.endedAgents) { agent in
                        agentCard(agent)
                    }
                }
            }
        }
        .padding(.top, 4)
    }

    private func agentCard(_ agent: AgentDto) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            NavigationLink(value: agent) {
                VStack(alignment: .leading, spacing: 9) {
                    HStack(alignment: .center, spacing: 8) {
                        if agent.status == .running {
                            CajexStatusDotView(color: palette.emerald, size: 7)
                        }
                        Text(agent.name.isEmpty ? agent.agentId : agent.name)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(palette.textPrimary)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        AgentStatusBadge(status: agent.status)
                    }

                    HStack(spacing: 6) {
                        if !agent.program.isEmpty {
                            CajexPillView(
                                agent.program,
                                foreground: palette.textSecondary,
                                background: palette.pillNeutral,
                                isMonospaced: true
                            )
                        }
                        if !agent.role.isEmpty {
                            CajexPillView(
                                agent.role,
                                foreground: palette.textSecondary,
                                background: palette.pillNeutral
                            )
                        }
                        if !agent.workingDirectory.isEmpty {
                            let directoryLabel = URL(fileURLWithPath: agent.workingDirectory).lastPathComponent
                            CajexPillView(
                                directoryLabel.isEmpty ? agent.workingDirectory : directoryLabel,
                                foreground: palette.cyan,
                                background: palette.cyanSoft,
                                isMonospaced: true
                            )
                        }
                        Spacer(minLength: 0)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            HStack {
                if !agent.permissionLevelDisplayLabel.isEmpty {
                    Text("權限：\(agent.permissionLevelDisplayLabel)")
                        .font(.caption2.monospaced())
                        .foregroundStyle(palette.textMuted)
                } else if let exitCode = agent.exitCode, agent.status == .exited {
                    Text("Exit code: \(exitCode)")
                        .font(.caption2.monospaced())
                        .foregroundStyle(exitCode == 0 ? palette.emerald : palette.rose)
                } else {
                    Text(agent.agentId)
                        .font(.caption2.monospaced())
                        .foregroundStyle(palette.textMuted)
                        .lineLimit(1)
                }
                Spacer()
                HStack(spacing: 8) {
                    if agent.status.isLive {
                        Button {
                            pendingStopAgent = agent
                        } label: {
                            Text("停止")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(palette.rose)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(palette.roseSoft)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    NavigationLink(value: agent) {
                        Text("檢視串流 ›")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(palette.textMuted)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .background(palette.surface)
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .stroke(
                    agent.status == .running ? palette.emeraldBorder : palette.borderHairline,
                    lineWidth: 1
                )
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func messageCard(_ text: String, isError: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(isError ? palette.rose : palette.emerald)
            Text(text)
                .font(.caption)
                .foregroundStyle(palette.textPrimary)
            Spacer()
            Button {
                viewModel.clearFeedback()
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(palette.textMuted)
            }
        }
        .padding(11)
        .background(isError ? palette.roseSoft : palette.emeraldSoft)
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .stroke(isError ? palette.roseBorder : palette.emeraldBorder, lineWidth: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func emptyCard(icon: String, title: String, subtitle: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 30))
                .foregroundStyle(palette.amber)
            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(palette.textPrimary)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(palette.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(24)
        .background(palette.surface)
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .stroke(palette.borderHairline, lineWidth: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

public struct AgentStatusBadge: View {
    public let status: AgentStatusVo
    private let palette = CajexPalette()

    public init(status: AgentStatusVo) {
        self.status = status
    }

    public var body: some View {
        CajexPillView(
            statusLabel,
            foreground: badgeColor,
            background: badgeColor.opacity(0.16),
            border: badgeColor.opacity(0.32)
        )
    }

    private var statusLabel: String {
        switch status {
        case .running: return "● 執行中"
        case .starting: return "◌ 啟動中"
        case .queued: return "◷ 排隊中"
        case .frozen: return "❄ 已凍結"
        case .exited: return "✓ 已結束"
        case .unknown: return "未知"
        }
    }

    private var badgeColor: Color {
        switch status {
        case .running: return palette.emerald
        case .starting, .queued: return palette.cyan
        case .frozen: return palette.violet
        case .exited: return palette.textSecondary
        case .unknown: return palette.amber
        }
    }
}
