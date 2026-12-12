import SwiftUI
import CajexDomain

/// Tab 3 — Projects & Daemon management: Project open/close & freeze/thaw controls + active Daemon details & actions.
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
            VStack(alignment: .leading, spacing: 14) {
                if let errorMessage = viewModel.errorMessage ?? agentsViewModel.errorMessage {
                    statusMessageCard(errorMessage, isError: true)
                } else if let feedback = viewModel.feedbackMessage ?? agentsViewModel.feedbackMessage {
                    statusMessageCard(feedback, isError: false)
                }

                projectsSection
                daemonControlSection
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
            "高風險操作（步驟 1/2）：停止遠端 Cajex Daemon？",
            isPresented: $showingStopDaemonStepOne,
            titleVisibility: .visible
        ) {
            Button("繼續進行最終確認", role: .destructive) {
                showingStopDaemonFinalAlert = true
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("停止後此主機所有執行中的 Agents 與遠端連線都會中斷，必須回到主機本機才能重新啟動 Daemon。")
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

    private var projectsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("已註冊專案 (\(viewModel.projects.count))")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(palette.textMuted)
                Spacer()
                if connectionViewModel.status.isAuthenticated && !viewModel.projects.isEmpty {
                    HStack(spacing: 8) {
                        Button {
                            Task { await agentsViewModel.freezeAllProjects() }
                        } label: {
                            Text("❄ Freeze All")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(palette.violet)
                        }
                        .disabled(agentsViewModel.isMutating)

                        Button {
                            Task { await agentsViewModel.thawAllProjects() }
                        } label: {
                            Text("☀ Thaw All")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(palette.amber)
                        }
                        .disabled(agentsViewModel.isMutating)
                    }
                }
            }

            if !connectionViewModel.status.isAuthenticated {
                emptyCard(
                    icon: "lock.shield",
                    title: "尚未完成連線驗證",
                    subtitle: "請先連線至 Daemon Server 後管理遠端專案。"
                )
            } else if viewModel.isLoading && viewModel.projects.isEmpty {
                HStack {
                    Spacer()
                    ProgressView().tint(palette.amber)
                    Spacer()
                }
                .padding(.vertical, 36)
            } else if viewModel.projects.isEmpty {
                emptyCard(
                    icon: "folder",
                    title: "目前沒有已註冊專案",
                    subtitle: "請於主機本機使用 `cajex project add <folder>` 註冊專案。"
                )
            } else {
                ForEach(viewModel.projects) { project in
                    projectCard(project)
                }
            }
        }
    }

    private func projectCard(_ project: ProjectDto) -> some View {
        let isActive = viewModel.activeProject?.projectId == project.projectId
        let isFrozen = agentsViewModel.isProjectFrozen(project.projectId)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(project.name)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(palette.textPrimary)
                        if isActive {
                            CajexPillView("使用中", foreground: palette.amber, background: palette.amberSoft, border: palette.amberBorder)
                        }
                        if isFrozen {
                            CajexPillView("❄ Frozen", foreground: palette.violet, background: palette.violetSoft, border: palette.violetBorder)
                        }
                    }

                    HStack(spacing: 6) {
                        if !project.currentBranch.isEmpty {
                            Text("⎇ \(project.currentBranch)")
                                .foregroundStyle(palette.cyan)
                        }
                        Text(project.rootPath)
                            .foregroundStyle(palette.textMuted)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .font(.caption2.monospaced())
                }

                Spacer()

                CajexPillView(
                    project.isOpen ? "開啟中" : "已關閉",
                    foreground: project.isOpen ? palette.emerald : palette.textSecondary,
                    background: project.isOpen ? palette.emeraldSoft : palette.pillNeutral
                )
            }

            HStack(spacing: 8) {
                if !isActive {
                    Button {
                        viewModel.selectProject(projectId: project.projectId)
                    } label: {
                        Text("切換至此專案")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(palette.amber)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(palette.amberSoft)
                            .overlay {
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(palette.amberBorder, lineWidth: 1)
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }

                Button {
                    Task {
                        if project.isOpen {
                            await viewModel.closeProject(projectId: project.projectId)
                        } else {
                            await viewModel.openProject(projectId: project.projectId)
                        }
                    }
                } label: {
                    Text(project.isOpen ? "關閉專案" : "開啟專案")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.textPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(palette.surfaceElevated)
                        .overlay {
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(palette.borderHairline, lineWidth: 1)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .disabled(viewModel.isMutating)

                Button {
                    Task {
                        if isFrozen {
                            await agentsViewModel.thawProject(projectId: project.projectId)
                        } else {
                            await agentsViewModel.freezeProject(projectId: project.projectId)
                        }
                    }
                } label: {
                    Text(isFrozen ? "☀ 解凍" : "❄ 凍結")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isFrozen ? palette.amber : palette.violet)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(isFrozen ? palette.amberSoft : palette.violetSoft)
                        .overlay {
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(isFrozen ? palette.amberBorder : palette.violetBorder, lineWidth: 1)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .disabled(agentsViewModel.isMutating)
            }
        }
        .padding(14)
        .background(palette.surface)
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .stroke(isActive ? palette.amberBorder : palette.borderHairline, lineWidth: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var daemonControlSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("DAEMON SERVER 資訊與控制")
                .font(.caption.weight(.bold))
                .foregroundStyle(palette.textMuted)

            VStack(alignment: .leading, spacing: 12) {
                if let active = connectionViewModel.activeConnection {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 7) {
                                CajexStatusDotView(
                                    color: connectionViewModel.status.isAuthenticated ? palette.emerald : palette.amber,
                                    size: 8
                                )
                                Text(active.host)
                                    .font(.headline.weight(.bold))
                                    .foregroundStyle(palette.textPrimary)
                            }
                            Text(active.endpoint)
                                .font(.caption.monospaced())
                                .foregroundStyle(palette.cyan)
                                .textSelection(.enabled)
                        }
                        Spacer()
                        if let version = connectionViewModel.daemonVersion {
                            CajexPillView(
                                "v\(version)",
                                foreground: palette.emerald,
                                background: palette.emeraldSoft,
                                isMonospaced: true
                            )
                        }
                    }

                    Divider().overlay(palette.borderHairline)

                    HStack {
                        Text("已配對裝置")
                            .foregroundStyle(palette.textSecondary)
                        Spacer()
                        Text(connectionViewModel.connectedDeviceName ?? active.deviceName)
                            .foregroundStyle(palette.textPrimary)
                    }
                    .font(.caption)

                    HStack {
                        Text("行動網路")
                            .foregroundStyle(palette.textSecondary)
                        Spacer()
                        Text(connectionViewModel.lastNetworkSummary)
                            .foregroundStyle(palette.textPrimary)
                    }
                    .font(.caption)
                }

                HStack(spacing: 8) {
                    Button(action: onOpenServerSwitcher) {
                        Label("切換主機", systemImage: "arrow.left.arrow.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.textPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(palette.surfaceElevated)
                            .overlay {
                                RoundedRectangle(cornerRadius: 11)
                                    .stroke(palette.borderHairline, lineWidth: 1)
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 11))
                    }

                    Button {
                        Task {
                            await connectionViewModel.disconnect()
                            onReturnToHub()
                        }
                    } label: {
                        Label("中斷連線", systemImage: "pause.circle")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.amber)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(palette.amberSoft)
                            .overlay {
                                RoundedRectangle(cornerRadius: 11)
                                    .stroke(palette.amberBorder, lineWidth: 1)
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 11))
                    }
                    .disabled(connectionViewModel.isBusy)
                }

                if connectionViewModel.status.isAuthenticated {
                    Button(role: .destructive) {
                        showingStopDaemonStepOne = true
                    } label: {
                        Label("停止遠端 Cajex Daemon（需雙重確認）", systemImage: "power")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(palette.rose)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(palette.roseSoft)
                            .overlay {
                                RoundedRectangle(cornerRadius: 11)
                                    .stroke(palette.roseBorder, lineWidth: 1)
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 11))
                    }
                    .disabled(connectionViewModel.isBusy)
                }
            }
            .padding(14)
            .background(palette.surface)
            .overlay {
                RoundedRectangle(cornerRadius: 16)
                    .stroke(palette.borderHairline, lineWidth: 1)
            }
            .clipShape(RoundedRectangle(cornerRadius: 16))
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
