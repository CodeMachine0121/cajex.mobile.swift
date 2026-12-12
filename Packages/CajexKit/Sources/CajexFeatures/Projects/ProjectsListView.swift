import SwiftUI
import CajexDomain

/// Tab 3 — Projects & server: a project list (tap to switch, "•••" for open/close and freeze/thaw)
/// and one row for the active Daemon Server whose "•••" holds switch / disconnect / stop.
public struct ProjectsListView: View {
    private let viewModel: ProjectsViewModel
    private let agentsViewModel: AgentsViewModel
    private let connectionViewModel: ConnectionViewModel
    private let onOpenServerSwitcher: () -> Void
    private let onReturnToHub: () -> Void
    private let palette = CajexPalette()

    @State private var showingStopDaemonStepOne = false
    @State private var showingStopDaemonFinalAlert = false

    public init(
        viewModel: ProjectsViewModel,
        agentsViewModel: AgentsViewModel,
        connectionViewModel: ConnectionViewModel,
        onOpenServerSwitcher: @escaping () -> Void,
        onReturnToHub: @escaping () -> Void
    ) {
        self.viewModel = viewModel
        self.agentsViewModel = agentsViewModel
        self.connectionViewModel = connectionViewModel
        self.onOpenServerSwitcher = onOpenServerSwitcher
        self.onReturnToHub = onReturnToHub
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let errorMessage = viewModel.errorMessage ?? agentsViewModel.errorMessage {
                    statusMessageCard(errorMessage, isError: true)
                } else if let feedback = viewModel.feedbackMessage ?? agentsViewModel.feedbackMessage {
                    statusMessageCard(feedback, isError: false)
                }

                projectsSection
                serverSection
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(palette.canvas.ignoresSafeArea())
        .refreshable {
            await viewModel.reload()
            await agentsViewModel.reload()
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
    }

    @ViewBuilder
    private var projectsSection: some View {
        if !connectionViewModel.status.isAuthenticated {
            emptyCard(icon: "lock", title: "尚未連線")
        } else if viewModel.isLoading && viewModel.projects.isEmpty {
            HStack {
                Spacer()
                ProgressView().tint(palette.amber)
                Spacer()
            }
            .padding(.vertical, 36)
        } else if viewModel.projects.isEmpty {
            emptyCard(icon: "folder", title: "沒有專案", detail: "在主機執行 cajex project add <folder>")
        } else {
            CajexListGroup("專案") {
                Menu {
                    Button {
                        Task { await agentsViewModel.freezeAllProjects() }
                    } label: {
                        Label("全部凍結", systemImage: "snowflake")
                    }
                    Button {
                        Task { await agentsViewModel.thawAllProjects() }
                    } label: {
                        Label("全部解除凍結", systemImage: "sun.max")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.body)
                        .foregroundStyle(palette.textSecondary)
                        .frame(width: 44, height: 32)
                }
                .disabled(agentsViewModel.isMutating)
                .accessibilityLabel("全部專案動作")
            } content: {
                ForEach(Array(viewModel.projects.enumerated()), id: \.element.id) { index, project in
                    if index > 0 {
                        CajexRowDivider(leadingInset: 44)
                    }
                    ProjectRowView(
                        project: project,
                        isActive: viewModel.activeProject?.projectId == project.projectId,
                        isFrozen: agentsViewModel.isProjectFrozen(project.projectId),
                        isMutating: viewModel.isMutating || agentsViewModel.isMutating,
                        onSelect: { viewModel.selectProject(projectId: project.projectId) },
                        onToggleOpen: {
                            Task {
                                if project.isOpen {
                                    await viewModel.closeProject(projectId: project.projectId)
                                } else {
                                    await viewModel.openProject(projectId: project.projectId)
                                }
                            }
                        },
                        onToggleFreeze: {
                            Task {
                                if agentsViewModel.isProjectFrozen(project.projectId) {
                                    await agentsViewModel.thawProject(projectId: project.projectId)
                                } else {
                                    await agentsViewModel.freezeProject(projectId: project.projectId)
                                }
                            }
                        }
                    )
                }
            }
        }
    }

    @ViewBuilder
    private var serverSection: some View {
        if let active = connectionViewModel.activeConnection {
            let isConnected = connectionViewModel.status.isAuthenticated
            CajexListGroup("主機") {
                HStack(spacing: 12) {
                    CajexStatusDotView(color: isConnected ? palette.emerald : palette.amber, size: 8)
                        .frame(width: 20)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(active.host)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(palette.textPrimary)
                            .lineLimit(1)
                        Text([connectionViewModel.connectedDeviceName ?? active.deviceName,
                              connectionViewModel.daemonVersion.map { "v\($0)" }]
                            .compactMap { $0 }
                            .joined(separator: " · "))
                            .font(.caption.monospaced())
                            .foregroundStyle(palette.textMuted)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)

                    Menu {
                        Button(action: onOpenServerSwitcher) {
                            Label("切換主機", systemImage: "arrow.left.arrow.right")
                        }
                        Button {
                            Task {
                                await connectionViewModel.disconnect()
                                onReturnToHub()
                            }
                        } label: {
                            Label("中斷連線", systemImage: "pause.circle")
                        }
                        .disabled(connectionViewModel.isBusy)
                        if isConnected {
                            Divider()
                            Button(role: .destructive) {
                                showingStopDaemonStepOne = true
                            } label: {
                                Label("停止 Daemon", systemImage: "power")
                            }
                            .disabled(connectionViewModel.isBusy)
                        }
                    } label: {
                        CajexOverflowLabel()
                    }
                    .accessibilityLabel("\(active.host) 更多動作")
                }
                .padding(.leading, 12)
                .padding(.vertical, 6)
                .frame(minHeight: 56)
            }
        }
    }

    private func statusMessageCard(_ text: String, isError: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(isError ? palette.rose : palette.emerald)
            Text(text)
                .font(.caption)
                .foregroundStyle(palette.textPrimary)
            Spacer()
            Button {
                viewModel.clearFeedback()
                agentsViewModel.clearFeedback()
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(palette.textMuted)
                    .frame(width: 32, height: 32)
            }
            .accessibilityLabel("關閉訊息")
        }
        .padding(11)
        .background(isError ? palette.roseSoft : palette.emeraldSoft)
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .stroke(isError ? palette.roseBorder : palette.emeraldBorder, lineWidth: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func emptyCard(icon: String, title: String, detail: String? = nil) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 28))
                .foregroundStyle(palette.textMuted)
            Text(title)
                .font(.headline)
                .foregroundStyle(palette.textPrimary)
            if let detail {
                Text(detail)
                    .font(.caption.monospaced())
                    .foregroundStyle(palette.textSecondary)
                    .multilineTextAlignment(.center)
            }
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
