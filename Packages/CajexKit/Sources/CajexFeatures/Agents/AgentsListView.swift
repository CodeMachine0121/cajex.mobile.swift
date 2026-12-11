import SwiftUI
import CajexDomain

public struct AgentsListView: View {
    private let viewModel: AgentsViewModel
    private let connectionViewModel: ConnectionViewModel
    private let scopedProject: ProjectDto?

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
        List {
            if let errorMessage = viewModel.errorMessage {
                Text(errorMessage)
                    .foregroundStyle(.red)
                    .font(.callout)
            }

            if !connectionViewModel.status.isAuthenticated {
                ContentUnavailableView(
                    "尚未完成遠端配對",
                    systemImage: "cpu",
                    description: Text("配對後即可查看並操控執行中的 Agents。")
                )
            } else if viewModel.agents.isEmpty && !viewModel.isLoading {
                ContentUnavailableView(
                    "目前沒有 Agent",
                    systemImage: "terminal",
                    description: Text(scopedProject == nil ? "請選擇專案或點擊右上角啟動新 Agent。" : "點擊右上角按鈕在此專案啟動新 Agent。")
                )
            } else {
                ForEach(viewModel.agents) { agent in
                    NavigationLink {
                        AgentDetailView(
                            viewModel: viewModel.makeDetailViewModel(for: agent),
                            connectionViewModel: connectionViewModel
                        )
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(agent.name.isEmpty ? agent.agentId : agent.name)
                                    .font(.headline)
                                HStack(spacing: 8) {
                                    if !agent.program.isEmpty {
                                        Text(agent.program)
                                            .font(.caption.monospaced())
                                            .foregroundStyle(.secondary)
                                    }
                                    if !agent.role.isEmpty {
                                        Text(agent.role)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            Spacer()
                            AgentStatusBadge(status: agent.status)
                        }
                        .padding(.vertical, 2)
                    }
                    .swipeActions(edge: .trailing) {
                        if agent.status.isLive {
                            Button("停止", role: .destructive) {
                                pendingStopAgent = agent
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(scopedProject == nil ? "Agents" : scopedProject!.name)
        .toolbar {
            if scopedProject != nil, connectionViewModel.status.isAuthenticated {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showingStartSheet = true
                    } label: {
                        Label("啟動 Agent", systemImage: "play.circle.fill")
                    }
                    .disabled(viewModel.isMutating)
                }
            }
        }
        .refreshable {
            await viewModel.reload()
        }
        .task(id: connectionViewModel.reconnectEpoch) {
            await viewModel.reload()
        }
        .sheet(isPresented: $showingStartSheet) {
            if let scopedProject {
                StartAgentSheet(project: scopedProject) { name, program, dir in
                    let started = await viewModel.startAgent(
                        projectId: scopedProject.projectId,
                        name: name,
                        program: program,
                        workingDirectory: dir
                    )
                    if started {
                        showingStartSheet = false
                    }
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
                Button("確定停止 \(target.name)", role: .destructive) {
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
}

public struct AgentStatusBadge: View {
    public let status: AgentStatusVo

    public init(status: AgentStatusVo) {
        self.status = status
    }

    public var body: some View {
        Text(status.displayLabel)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(badgeColor.opacity(0.16))
            .foregroundStyle(badgeColor)
            .clipShape(Capsule())
    }

    private var badgeColor: Color {
        switch status {
        case .running: return .green
        case .starting, .queued: return .blue
        case .frozen: return .purple
        case .exited: return .secondary
        case .unknown: return .orange
        }
    }
}

private struct StartAgentSheet: View {
    let project: ProjectDto
    let onStart: (String, String, String) async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name = "mobile-agent"
    @State private var program = ""
    @State private var workingDirectory = ""
    @State private var isSubmitting = false

    var body: some View {
        NavigationStack {
            Form {
                Section("基本設定") {
                    TextField("Agent 名稱", text: $name)
                    TextField("Agent Program（留空使用預設，如 claude-code / junie / codex）", text: $program)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                        .autocorrectionDisabled()
                    TextField("工作目錄（留空使用專案根目錄）", text: $workingDirectory)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                        .autocorrectionDisabled()
                }
            }
            .navigationTitle("啟動新 Agent")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("啟動") {
                        isSubmitting = true
                        Task {
                            await onStart(name, program, workingDirectory)
                            isSubmitting = false
                        }
                    }
                    .disabled(isSubmitting || name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}
