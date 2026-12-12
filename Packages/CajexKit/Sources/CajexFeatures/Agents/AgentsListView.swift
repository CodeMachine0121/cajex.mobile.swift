import SwiftUI
import CajexDomain

/// Tab 1 — Agents list with status filter pills, styled Agent cards, Start New Agent sheet,
/// and live streaming push detail.
public struct AgentsListView: View {
    public enum Filter: String, CaseIterable, Identifiable, Sendable {
        case all = "全部"
        case running = "執行中"
        case queued = "排隊中"
        case exited = "已結束"

        public var id: String { rawValue }
    }

    private let viewModel: AgentsViewModel
    private let connectionViewModel: ConnectionViewModel
    private let scopedProject: ProjectDto?
    private let palette = CajexPalette()

    @State private var filter: Filter = .all
    @State private var showingStartSheet = false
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

                filterBar

                if let scopedProject, connectionViewModel.status.isAuthenticated {
                    Button {
                        showingStartSheet = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "plus")
                            Text("啟動新 Agent（\(scopedProject.name)）")
                        }
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(palette.onAmber)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(palette.amber)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .disabled(viewModel.isMutating)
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
                } else if filteredAgents.isEmpty {
                    emptyCard(
                        icon: "cpu",
                        title: filter == .all ? "目前沒有 Agent" : "此分類下沒有 Agent",
                        subtitle: "可切換篩選條件，或點擊上方按鈕在此專案啟動新 Agent。"
                    )
                } else {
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
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(palette.canvas.ignoresSafeArea())
        .refreshable {
            await viewModel.reload()
        }
        .navigationDestination(for: AgentDto.self) { agent in
            AgentDetailView(
                viewModel: viewModel.makeDetailViewModel(for: agent),
                connectionViewModel: connectionViewModel
            )
        }
        .sheet(isPresented: $showingStartSheet) {
            if let scopedProject {
                StartAgentView(project: scopedProject) { name, program, permissionLevel, dir in
                    let started = await viewModel.startAgent(
                        projectId: scopedProject.projectId,
                        name: name,
                        program: program,
                        permissionLevel: permissionLevel,
                        workingDirectory: dir
                    )
                    if started != nil {
                        showingStartSheet = false
                        return nil
                    }
                    return viewModel.errorMessage ?? "無法啟動 Agent，請檢查 Daemon 狀態後再試。"
                }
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
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Filter.allCases) { item in
                    let isSelected = filter == item
                    Button {
                        filter = item
                    } label: {
                        Text("\(item.rawValue) (\(count(for: item)))")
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
        switch filter {
        case .all:
            return viewModel.agents
        case .running:
            return viewModel.agents.filter { $0.status == .running || $0.status == .starting }
        case .queued:
            return viewModel.agents.filter { $0.status == .queued || $0.status == .frozen }
        case .exited:
            return viewModel.agents.filter { $0.status == .exited }
        }
    }

    private func count(for item: Filter) -> Int {
        switch item {
        case .all:
            return viewModel.agents.count
        case .running:
            return viewModel.agents.filter { $0.status == .running || $0.status == .starting }.count
        case .queued:
            return viewModel.agents.filter { $0.status == .queued || $0.status == .frozen }.count
        case .exited:
            return viewModel.agents.filter { $0.status == .exited }.count
        }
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
                if !agent.permissionLevel.isEmpty {
                    Text("權限：\(agent.permissionLevel)")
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
