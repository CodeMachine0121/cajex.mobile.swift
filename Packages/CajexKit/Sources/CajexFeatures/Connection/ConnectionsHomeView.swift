import SwiftUI
import AuthenticationServices
import CajexDomain

/// Tier 1 — Multi-Daemon Server Hub: Hero active Daemon card, saved servers switching / disconnect / unpair,
/// embedded Tailscale node status with in-app login, and Add Connection sheet.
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
            VStack(alignment: .leading, spacing: 14) {
                headerBar

                if let authURL = viewModel.tailscaleStatus.authURL {
                    tailscaleLoginBanner(authURL: authURL)
                }

                if let errorMessage = viewModel.errorMessage {
                    feedbackBanner(message: errorMessage, isError: true)
                } else if let noticeMessage = viewModel.noticeMessage {
                    feedbackBanner(message: noticeMessage, isError: false)
                }

                activeServerSection
                otherServersSection
                tailscaleStatusSection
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
        .confirmationDialog(
            "確定要移除並解除配對嗎？",
            isPresented: Binding(
                get: { pendingDeletion != nil },
                set: { if !$0 { pendingDeletion = nil } }
            ),
            titleVisibility: .visible,
            presenting: pendingDeletion
        ) { connection in
            Button("撤銷裝置並移除主機", role: .destructive) {
                pendingDeletion = nil
                Task { await viewModel.delete(connectionId: connection.connectionId) }
            }
            Button("取消", role: .cancel) {
                pendingDeletion = nil
            }
        } message: { connection in
            Text("將通知 \(connection.host) 撤銷此 iPhone，並清除 Keychain 憑證；日後需重新產生 6 位數配對碼才能再次連線。")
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
            Text("停止後該主機上所有執行中的 Agents 與遠端連線都會立即中斷，必須回到主機本機才能重新啟動 Daemon。")
        }
        .alert("最終確認（步驟 2/2）：立即停止 Daemon", isPresented: $showingStopDaemonFinalAlert) {
            Button("立即停止遠端 Daemon", role: .destructive) {
                Task { await viewModel.stopRemoteDaemon() }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("確認要向 \(viewModel.activeConnection?.host ?? "目前主機") 送出 StopDaemon 指令嗎？")
        }
    }

    private var headerBar: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 9) {
                    Text("CX")
                        .font(.caption.monospaced().weight(.black))
                        .foregroundStyle(palette.onAmber)
                        .frame(width: 28, height: 28)
                        .background(palette.amber)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    Text("Cajex")
                        .font(.largeTitle.weight(.bold))
                        .foregroundStyle(palette.textPrimary)
                }

                HStack(spacing: 6) {
                    CajexStatusDotView(
                        color: viewModel.tailscaleStatus.isRunning ? palette.emerald : palette.amber,
                        size: 6
                    )
                    Text(tailscaleSubtitle)
                        .font(.caption.monospaced())
                        .foregroundStyle(palette.textSecondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(palette.surface)
                .overlay {
                    Capsule().stroke(palette.borderHairline, lineWidth: 1)
                }
                .clipShape(Capsule())
            }

            Spacer()

            HStack(spacing: 8) {
                Button {
                    Task { await viewModel.refreshConnection(markReconnecting: false, reason: nil) }
                } label: {
                    Group {
                        if viewModel.isBusy {
                            ProgressView().controlSize(.small).tint(palette.textPrimary)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(palette.textPrimary)
                        }
                    }
                    .frame(width: 36, height: 36)
                    .background(palette.surface)
                    .overlay {
                        Circle().stroke(palette.borderHairline, lineWidth: 1)
                    }
                    .clipShape(Circle())
                }
                .disabled(viewModel.isBusy)
                .accessibilityLabel("重新檢查連線")

                Button {
                    addConnectionSheet = AddConnectionPresentation(
                        viewModel: addConnectionViewModelFactory(),
                        initialMode: .qrCode
                    )
                } label: {
                    Image(systemName: "plus")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(palette.onAmber)
                        .frame(width: 36, height: 36)
                        .background(palette.amber)
                        .clipShape(Circle())
                }
                .disabled(viewModel.isBusy)
                .accessibilityLabel("新增 Daemon Server")
            }
        }
    }

    private var activeServerSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("使用中的 DAEMON SERVER")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(palette.textMuted)
                Spacer()
                if viewModel.activeConnection != nil {
                    CajexPillView(
                        heroBadgeLabel,
                        foreground: heroAccentColor,
                        background: heroAccentColor.opacity(0.16),
                        border: heroAccentColor.opacity(0.35)
                    )
                }
            }

            if let active = viewModel.activeConnection {
                activeHeroCard(active)
            } else {
                emptyServersCard
            }
        }
    }

    private func activeHeroCard(_ active: SavedConnectionDto) -> some View {
        let isConnected = viewModel.status.isAuthenticated
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        CajexStatusDotView(color: heroAccentColor, size: 9)
                        Text(active.host)
                            .font(.title3.weight(.bold))
                            .foregroundStyle(palette.textPrimary)
                            .lineLimit(1)
                    }

                    Text(active.endpoint)
                        .font(.caption.monospaced())
                        .foregroundStyle(palette.cyan)
                        .lineLimit(1)
                        .textSelection(.enabled)

                    HStack(spacing: 6) {
                        Text(viewModel.connectedDeviceName ?? active.deviceName)
                        if let version = viewModel.daemonVersion {
                            Text("·")
                            Text("Daemon v\(version)")
                                .font(.caption2.monospaced())
                        }
                    }
                    .font(.caption2)
                    .foregroundStyle(palette.textMuted)
                }

                Spacer()

                Menu {
                    Button {
                        Task { await viewModel.refreshConnection(markReconnecting: false, reason: nil) }
                    } label: {
                        Label("重新檢查連線狀態", systemImage: "arrow.clockwise")
                    }

                    if isConnected {
                        Button {
                            Task { await viewModel.disconnect() }
                        } label: {
                            Label("中斷連線（保留主機）", systemImage: "pause.circle")
                        }

                        Divider()

                        Button(role: .destructive) {
                            showingStopDaemonStepOne = true
                        } label: {
                            Label("停止遠端 Cajex Daemon", systemImage: "power")
                        }
                    }

                    Divider()

                    Button(role: .destructive) {
                        pendingDeletion = active
                    } label: {
                        Label("撤銷裝置並解除配對", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(palette.textPrimary)
                        .frame(width: 34, height: 34)
                        .background(palette.surfaceElevated)
                        .overlay {
                            Circle().stroke(palette.borderHairline, lineWidth: 1)
                        }
                        .clipShape(Circle())
                }
            }

            if case .tailscaleUnavailable(let reason) = viewModel.status {
                Text(reason)
                    .font(.caption)
                    .foregroundStyle(palette.rose)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.roseSoft)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            } else if case .reconnecting(_, let detail) = viewModel.status {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small).tint(palette.cyan)
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(palette.cyan)
                }
            }

            VStack(spacing: 8) {
                if isConnected {
                    Button(action: onEnterWorkspace) {
                        HStack(spacing: 6) {
                            Text("進入 Cajex 工作區")
                            Image(systemName: "arrow.right")
                        }
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(palette.onAmber)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(palette.amber)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                } else {
                    Button {
                        Task {
                            let connected = await viewModel.reconnect()
                            if connected {
                                onEnterWorkspace()
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.clockwise")
                            Text("重新連線至 \(active.host)")
                        }
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(palette.onAmber)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(palette.amber)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .disabled(viewModel.isBusy)
                }

                HStack(spacing: 8) {
                    if isConnected {
                        Button {
                            Task { await viewModel.disconnect() }
                        } label: {
                            Label("中斷連線", systemImage: "pause.circle")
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
                        .disabled(viewModel.isBusy)
                    } else {
                        Button {
                            Task { await viewModel.refreshConnection(markReconnecting: false, reason: nil) }
                        } label: {
                            Label("重新檢查", systemImage: "arrow.clockwise")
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
                        .disabled(viewModel.isBusy)
                    }

                    Button(role: .destructive) {
                        pendingDeletion = active
                    } label: {
                        Label("解除配對", systemImage: "trash")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.rose)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(palette.roseSoft)
                            .overlay {
                                RoundedRectangle(cornerRadius: 11)
                                    .stroke(palette.roseBorder, lineWidth: 1)
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 11))
                    }
                    .disabled(viewModel.isBusy)
                }
            }
        }
        .padding(16)
        .background(
            LinearGradient(
                colors: [heroAccentColor.opacity(0.14), palette.surface],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .overlay {
            RoundedRectangle(cornerRadius: 20)
                .stroke(heroAccentColor.opacity(0.38), lineWidth: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    private var emptyServersCard: some View {
        VStack(spacing: 12) {
            Image(systemName: "antenna.radiowaves.left.and.right")
                .font(.system(size: 32))
                .foregroundStyle(palette.amber)

            Text("尚無已配對的 Daemon Server")
                .font(.headline.weight(.bold))
                .foregroundStyle(palette.textPrimary)

            Text("掃描 Mac 上 Cajex TUI Remote 視窗的 QR 碼，或輸入 6 位數配對碼開始遠端操作。")
                .font(.caption)
                .foregroundStyle(palette.textSecondary)
                .multilineTextAlignment(.center)

            HStack(spacing: 10) {
                Button {
                    addConnectionSheet = AddConnectionPresentation(
                        viewModel: addConnectionViewModelFactory(),
                        initialMode: .qrCode
                    )
                } label: {
                    Label("掃描 QR 配對", systemImage: "qrcode.viewfinder")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(palette.onAmber)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(palette.amber)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }

                Button {
                    addConnectionSheet = AddConnectionPresentation(
                        viewModel: addConnectionViewModelFactory(),
                        initialMode: .manual
                    )
                } label: {
                    Label("手動輸入", systemImage: "keyboard")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.textPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(palette.surfaceElevated)
                        .overlay {
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(palette.borderHairline, lineWidth: 1)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(palette.surface)
        .overlay {
            RoundedRectangle(cornerRadius: 20)
                .stroke(palette.borderHairline, lineWidth: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    private var otherServersSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("其他已儲存的 DAEMON SERVERS (\(viewModel.otherConnections.count))")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(palette.textMuted)
                Spacer()
                Button {
                    addConnectionSheet = AddConnectionPresentation(
                        viewModel: addConnectionViewModelFactory(),
                        initialMode: .qrCode
                    )
                } label: {
                    Text("＋ 新增")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.amber)
                }
                .disabled(viewModel.isBusy)
            }

            if viewModel.otherConnections.isEmpty {
                Text("目前沒有其他已儲存主機，點選右上角「＋」可配對多台 Mac 或 Linux Daemon。")
                    .font(.caption)
                    .foregroundStyle(palette.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(16)
                    .background(palette.surface)
                    .overlay {
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(palette.borderHairline, lineWidth: 1)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 16))
            } else {
                ForEach(viewModel.otherConnections) { connection in
                    ConnectionRowView(
                        connection: connection,
                        status: viewModel.status,
                        isBusy: viewModel.isBusy,
                        onSwitchAndEnter: {
                            Task {
                                let connected = await viewModel.selectServer(connectionId: connection.connectionId)
                                if connected {
                                    onEnterWorkspace()
                                }
                            }
                        },
                        onSetActive: {
                            Task { _ = await viewModel.selectServer(connectionId: connection.connectionId) }
                        },
                        onRemove: {
                            pendingDeletion = connection
                        }
                    )
                    .contextMenu {
                        Button {
                            Task {
                                let connected = await viewModel.selectServer(connectionId: connection.connectionId)
                                if connected {
                                    onEnterWorkspace()
                                }
                            }
                        } label: {
                            Label("切換並進入工作區", systemImage: "bolt.fill")
                        }
                        Button(role: .destructive) {
                            pendingDeletion = connection
                        } label: {
                            Label("撤銷並移除主機", systemImage: "trash")
                        }
                    }
                }
            }
        }
    }

    private var tailscaleStatusSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("嵌入式 TAILSCALE 節點")
                .font(.caption.weight(.bold))
                .foregroundStyle(palette.textMuted)

            VStack(alignment: .leading, spacing: 10) {
                TailscaleNodeStatusView(status: viewModel.tailscaleStatus)

                Divider().overlay(palette.borderHairline)

                HStack {
                    Label("行動網路：\(viewModel.lastNetworkSummary)", systemImage: "antenna.radiowaves.left.and.right")
                    Spacer()
                    Text("前景自動重連：已啟用")
                }
                .font(.caption2)
                .foregroundStyle(palette.textMuted)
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

    private func tailscaleLoginBanner(authURL: URL) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Tailscale 內嵌節點尚未登入")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(palette.amber)
                Text("在 App 內完成登入即可透過私有加密通道連上你的 Mac。")
                    .font(.caption)
                    .foregroundStyle(palette.textSecondary)
            }
            Spacer()
            Button {
                Task { await signInTailscale(authURL: authURL) }
            } label: {
                Text("登入")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(palette.onAmber)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(palette.amber)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }
        }
        .padding(14)
        .background(palette.amberSoft)
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .stroke(palette.amberBorder, lineWidth: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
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
            }
        }
        .padding(12)
        .background(isError ? palette.roseSoft : palette.cyanSoft)
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .stroke(isError ? palette.roseBorder : palette.cyanBorder, lineWidth: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var tailscaleSubtitle: String {
        switch viewModel.tailscaleStatus {
        case .running(let ips, let hostname):
            let primary = ips.first ?? (hostname.isEmpty ? "Tailnet" : hostname)
            return "Tailscale · \(primary)"
        case .needsLogin:
            return "Tailscale 需登入驗證"
        case .starting:
            return "Tailscale 啟動中..."
        case .stopped:
            return "Tailscale 待命中"
        case .failed:
            return "使用系統網路通道"
        }
    }

    private var heroAccentColor: Color {
        switch viewModel.status {
        case .connectedAuthenticated: return palette.emerald
        case .reconnecting: return palette.cyan
        case .disconnected, .unpaired: return palette.amber
        case .tailscaleUnavailable: return palette.rose
        }
    }

    private var heroBadgeLabel: String {
        switch viewModel.status {
        case .connectedAuthenticated: return "已連線"
        case .reconnecting: return "重連中"
        case .disconnected: return "已中斷"
        case .unpaired: return "未配對"
        case .tailscaleUnavailable: return "無法連線"
        }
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
