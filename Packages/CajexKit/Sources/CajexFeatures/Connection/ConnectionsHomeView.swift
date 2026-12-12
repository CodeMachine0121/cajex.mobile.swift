import SwiftUI
import AuthenticationServices
import CajexDomain

/// Tier 1 — Server Hub: one list of paired Daemon Servers, one primary action (open / reconnect the active server),
/// and every secondary or destructive action behind each row's "•••" menu.
/// Tailscale node details sit behind the status line under the title.
public struct ConnectionsHomeView: View {
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @Bindable private var viewModel: ConnectionViewModel
    private let addConnectionViewModelFactory: () -> AddConnectionViewModel
    private let onEnterWorkspace: () -> Void
    private let palette = CajexPalette()

    private struct AddConnectionPresentation: Identifiable {
        let id = UUID()
        let viewModel: AddConnectionViewModel
        let initialMode: AddConnectionView.PairingMode
    }

    @State private var addConnectionSheet: AddConnectionPresentation?
    @State private var pendingDeletion: SavedConnectionDto?
    @State private var showingNetworkDetails = false
    @State private var showingStopDaemonStepOne = false
    @State private var showingStopDaemonFinalAlert = false

    public init(
        viewModel: ConnectionViewModel,
        addConnectionViewModelFactory: @escaping () -> AddConnectionViewModel,
        onEnterWorkspace: @escaping () -> Void
    ) {
        self.viewModel = viewModel
        self.addConnectionViewModelFactory = addConnectionViewModelFactory
        self.onEnterWorkspace = onEnterWorkspace
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header

                if let authURL = viewModel.tailscaleStatus.authURL {
                    tailscaleLoginBanner(authURL: authURL)
                }

                if let errorMessage = viewModel.errorMessage {
                    feedbackBanner(message: errorMessage, isError: true)
                } else if let noticeMessage = viewModel.noticeMessage {
                    feedbackBanner(message: noticeMessage, isError: false)
                }

                if viewModel.connections.isEmpty {
                    emptyServersCard
                } else {
                    serversSection
                    if let active = viewModel.activeConnection {
                        primaryAction(for: active)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
        .background(palette.canvas.ignoresSafeArea())
        .refreshable {
            await viewModel.refreshConnection(markReconnecting: false, reason: nil)
        }
        .sheet(item: $addConnectionSheet) { presentation in
            AddConnectionView(
                viewModel: presentation.viewModel,
                initialMode: presentation.initialMode
            ) {
                addConnectionSheet = nil
                onEnterWorkspace()
            }
        }
        .sheet(isPresented: $showingNetworkDetails) {
            NetworkStatusSheet(
                tailscaleStatus: viewModel.tailscaleStatus,
                networkSummary: viewModel.lastNetworkSummary,
                onDismiss: { showingNetworkDetails = false }
            )
            .presentationDetents([.height(260)])
        }
        .confirmationDialog(
            "解除配對並移除主機？",
            isPresented: Binding(
                get: { pendingDeletion != nil },
                set: { if !$0 { pendingDeletion = nil } }
            ),
            titleVisibility: .visible,
            presenting: pendingDeletion
        ) { connection in
            Button("解除配對", role: .destructive) {
                pendingDeletion = nil
                Task { await viewModel.delete(connectionId: connection.connectionId) }
            }
            Button("取消", role: .cancel) {
                pendingDeletion = nil
            }
        } message: { connection in
            Text("\(connection.host) 將撤銷此 iPhone，之後需重新配對。")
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
                Task { await viewModel.stopRemoteDaemon() }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text(viewModel.activeConnection?.host ?? "目前主機")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Cajex")
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(palette.textPrimary)

            Button {
                showingNetworkDetails = true
            } label: {
                HStack(spacing: 6) {
                    CajexStatusDotView(color: tailscaleColor, size: 6)
                    Text(tailscaleSummary)
                        .font(.subheadline)
                        .foregroundStyle(palette.textSecondary)
                        .lineLimit(1)
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(palette.textMuted)
                }
                .frame(minHeight: 32)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("網路狀態：\(tailscaleSummary)")
        }
        .padding(.top, 12)
    }

    private var serversSection: some View {
        CajexListGroup("主機") {
            ForEach(Array(viewModel.connections.enumerated()), id: \.element.id) { index, connection in
                if index > 0 {
                    CajexRowDivider()
                }
                ConnectionRowView(
                    connection: connection,
                    status: viewModel.status,
                    isBusy: viewModel.isBusy,
                    onTap: { openServer(connection) },
                    menuContent: { serverMenu(for: connection) }
                )
            }

            CajexRowDivider()

            Button {
                presentAddConnection(.qrCode)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "plus")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.amber)
                        .frame(width: 12)
                    Text("新增主機")
                        .font(.body)
                        .foregroundStyle(palette.amber)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .frame(minHeight: 52)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(viewModel.isBusy)
        }
    }

    @ViewBuilder
    private func serverMenu(for connection: SavedConnectionDto) -> some View {
        let isConnectedActive = connection.isActive && viewModel.status.isAuthenticated

        if connection.isActive {
            Button {
                Task { await viewModel.refreshConnection(markReconnecting: false, reason: nil) }
            } label: {
                Label("重新檢查", systemImage: "arrow.clockwise")
            }
        } else {
            Button {
                Task { _ = await viewModel.selectServer(connectionId: connection.connectionId) }
            } label: {
                Label("設為使用中", systemImage: "checkmark.circle")
            }
        }

        if isConnectedActive {
            Button {
                Task { await viewModel.disconnect() }
            } label: {
                Label("中斷連線", systemImage: "pause.circle")
            }

            Button(role: .destructive) {
                showingStopDaemonStepOne = true
            } label: {
                Label("停止 Daemon", systemImage: "power")
            }
        }

        Divider()

        Button(role: .destructive) {
            pendingDeletion = connection
        } label: {
            Label("解除配對", systemImage: "trash")
        }
    }

    /// The screen's single primary action: open the active server's workspace, or reconnect to it.
    @ViewBuilder
    private func primaryAction(for active: SavedConnectionDto) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if viewModel.status.isAuthenticated {
                Button(action: onEnterWorkspace) {
                    primaryLabel("開啟 \(active.host)", systemImage: "arrow.right")
                }
            } else {
                Button {
                    Task {
                        if await viewModel.reconnect() {
                            onEnterWorkspace()
                        }
                    }
                } label: {
                    primaryLabel("重新連線", systemImage: "arrow.clockwise")
                }
                .disabled(viewModel.isBusy)
            }

            if case .tailscaleUnavailable(let reason) = viewModel.status {
                Text(reason)
                    .font(.caption)
                    .foregroundStyle(palette.rose)
                    .lineLimit(2)
            } else if case .reconnecting = viewModel.status {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini).tint(palette.cyan)
                    Text("重新連線中…")
                        .font(.caption)
                        .foregroundStyle(palette.cyan)
                }
            }
        }
    }

    private func primaryLabel(_ title: String, systemImage: String) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .lineLimit(1)
            Image(systemName: systemImage)
        }
        .font(.body.weight(.semibold))
        .foregroundStyle(palette.onAmber)
        .frame(maxWidth: .infinity)
        .frame(minHeight: 50)
        .background(palette.amber)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var emptyServersCard: some View {
        VStack(spacing: 14) {
            Image(systemName: "desktopcomputer")
                .font(.system(size: 32))
                .foregroundStyle(palette.amber)

            Text("配對第一台主機")
                .font(.headline)
                .foregroundStyle(palette.textPrimary)

            Text("掃描 Cajex 顯示的 QR 碼。")
                .font(.subheadline)
                .foregroundStyle(palette.textSecondary)

            Button {
                presentAddConnection(.qrCode)
            } label: {
                primaryLabel("掃描 QR 碼", systemImage: "qrcode.viewfinder")
            }

            Button("改用配對碼") {
                presentAddConnection(.manual)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(palette.amber)
            .frame(minHeight: 44)
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(palette.surface)
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .stroke(palette.borderHairline, lineWidth: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func tailscaleLoginBanner(authURL: URL) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "person.crop.circle.badge.exclamationmark")
                .foregroundStyle(palette.amber)
            Text("Tailscale 需要登入")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.textPrimary)
            Spacer()
            Button {
                Task { await signInTailscale(authURL: authURL) }
            } label: {
                Text("登入")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(palette.onAmber)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 36)
                    .background(palette.amber)
                    .clipShape(Capsule())
            }
        }
        .padding(12)
        .background(palette.amberSoft)
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .stroke(palette.amberBorder, lineWidth: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func feedbackBanner(message: String, isError: Bool) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "info.circle.fill")
                .foregroundStyle(isError ? palette.rose : palette.cyan)
            Text(message)
                .font(.caption)
                .foregroundStyle(palette.textPrimary)
            Spacer()
            Button {
                viewModel.clearFeedback()
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(palette.textMuted)
                    .frame(width: 32, height: 32)
            }
            .accessibilityLabel("關閉訊息")
        }
        .padding(12)
        .background(isError ? palette.roseSoft : palette.cyanSoft)
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .stroke(isError ? palette.roseBorder : palette.cyanBorder, lineWidth: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var tailscaleSummary: String {
        switch viewModel.tailscaleStatus {
        case .running: return "Tailscale 已連上"
        case .needsLogin: return "Tailscale 需登入"
        case .starting: return "Tailscale 啟動中"
        case .stopped: return "Tailscale 待命"
        case .failed: return "使用系統網路"
        }
    }

    private var tailscaleColor: Color {
        switch viewModel.tailscaleStatus {
        case .running: return palette.emerald
        case .needsLogin: return palette.amber
        case .starting: return palette.cyan
        case .stopped: return palette.textMuted
        case .failed: return palette.rose
        }
    }

    private func openServer(_ connection: SavedConnectionDto) {
        if connection.isActive {
            if viewModel.status.isAuthenticated {
                onEnterWorkspace()
            } else {
                Task {
                    if await viewModel.reconnect() {
                        onEnterWorkspace()
                    }
                }
            }
            return
        }
        Task {
            if await viewModel.selectServer(connectionId: connection.connectionId) {
                onEnterWorkspace()
            }
        }
    }

    private func presentAddConnection(_ mode: AddConnectionView.PairingMode) {
        addConnectionSheet = AddConnectionPresentation(
            viewModel: addConnectionViewModelFactory(),
            initialMode: mode
        )
    }

    private func signInTailscale(authURL: URL) async {
        do {
            _ = try await webAuthenticationSession.authenticate(using: authURL, callbackURLScheme: "cajex")
        } catch ASWebAuthenticationSessionError.canceledLogin {
            return
        } catch {
            viewModel.reportTailscaleLoginFailure("無法開啟 Tailscale 登入頁：\(error.localizedDescription)")
        }
    }
}
