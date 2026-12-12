import SwiftUI
import AuthenticationServices
import CajexDomain

/// "新增 Daemon Server 連線" sheet with embedded Tailscale status/login and segmented QR Scanner / Manual Pairing toggle.
public struct AddConnectionView: View {
    public enum PairingMode: String, CaseIterable, Identifiable, Sendable {
        case qrCode = "QR 碼掃描"
        case manual = "手動輸入"

        public var id: String { rawValue }
    }

    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: AddConnectionViewModel
    private let onPaired: () -> Void
    private let palette = CajexPalette()

    @State private var mode: PairingMode
    @State private var scannerSessionId = UUID()
    /// The scanner delivers one result per session; after that it stays stopped until the user asks to scan again.
    @State private var hasScanned = false

    public init(
        viewModel: AddConnectionViewModel,
        initialMode: PairingMode = .qrCode,
        onPaired: @escaping () -> Void
    ) {
        self._viewModel = State(initialValue: viewModel)
        self._mode = State(initialValue: initialMode)
        self.onPaired = onPaired
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    tailscaleCard

                    Picker("配對方式", selection: $mode) {
                        ForEach(PairingMode.allCases) { item in
                            Text(item.rawValue).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)

                    if let errorMessage = viewModel.errorMessage {
                        errorCallout(errorMessage)
                    }

                    if mode == .qrCode {
                        qrSection
                    } else {
                        manualSection
                    }
                }
                .padding(16)
            }
            .background(palette.canvas.ignoresSafeArea())
            .navigationTitle("新增 Daemon Server")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(palette.barBackground, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("關閉") { dismiss() }
                        .foregroundStyle(palette.amber)
                }
            }
            .onChange(of: viewModel.didPair) { _, didPair in
                if didPair { onPaired() }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var tailscaleCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            TailscaleNodeStatusView(status: viewModel.tailscaleStatus)
            if let authURL = viewModel.tailscaleStatus.authURL {
                Button {
                    Task { await signIn(authURL: authURL) }
                } label: {
                    Label("在 App 內登入 Tailscale 網路", systemImage: "person.badge.key.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(palette.onAmber)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(palette.amber)
                        .clipShape(RoundedRectangle(cornerRadius: 11))
                }
            }
        }
        .padding(14)
        .background(palette.surface)
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .stroke(
                    viewModel.tailscaleStatus.isLoginRequired ? palette.amberBorder : palette.borderHairline,
                    lineWidth: 1
                )
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var qrSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let pending = viewModel.pendingQRPairing {
                pairingConfirmationCard(pending)
            } else {
                scannerFrame
            }

            Text("支援 URI 格式：cajex://pair?endpoint=...&code=NNN-NNN")
                .font(.caption2.monospaced())
                .foregroundStyle(palette.textMuted)
                .frame(maxWidth: .infinity, alignment: .center)

            VStack(alignment: .leading, spacing: 6) {
                Text("此 iPhone 的顯示名稱")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.textSecondary)
                TextField(
                    "例如：James 的 iPhone",
                    text: Binding(
                        get: { viewModel.deviceNameInput },
                        set: { viewModel.deviceNameInput = $0 }
                    )
                )
                    .font(.subheadline)
                    .foregroundStyle(palette.textPrimary)
                    .padding(12)
                    .background(palette.inputBackground)
                    .overlay {
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(palette.borderHairline, lineWidth: 1)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
        }
    }

    private func pairingConfirmationCard(_ pending: PairingPreviewDto) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("確認要配對的主機", systemImage: "checkmark.shield.fill")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(palette.textPrimary)

            VStack(alignment: .leading, spacing: 4) {
                Text(pending.host)
                    .font(.title2.monospaced().bold())
                    .foregroundStyle(palette.amber)
                    .lineLimit(3)
                    .minimumScaleFactor(0.6)
                    .textSelection(.enabled)
                Text(pending.endpoint)
                    .font(.caption.monospaced())
                    .foregroundStyle(palette.textMuted)
                    .lineLimit(2)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(palette.inputBackground)
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .stroke(palette.amberBorder, lineWidth: 1)
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))

            Text("請確認這個位址與 Mac 上 Cajex TUI Remote 視窗顯示的完全相同。若不同，請按「取消」——配對後，你輸入的指令與檢視的程式碼都會送往這台主機。")
                .font(.caption)
                .foregroundStyle(palette.textSecondary)

            HStack(spacing: 10) {
                Button {
                    viewModel.cancelQRPairing()
                    restartScanner()
                } label: {
                    Text("取消")
                        .font(.headline)
                        .foregroundStyle(palette.textPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .overlay {
                            RoundedRectangle(cornerRadius: 13)
                                .stroke(palette.borderStrong, lineWidth: 1)
                        }
                }

                Button {
                    Task { await viewModel.confirmQRPairing() }
                } label: {
                    Label("確認並配對", systemImage: "link")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(palette.onAmber)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(palette.amber)
                        .clipShape(RoundedRectangle(cornerRadius: 13))
                }
            }
        }
        .padding(14)
        .background(palette.surface)
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .stroke(palette.amberBorder, lineWidth: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func restartScanner() {
        hasScanned = false
        scannerSessionId = UUID()
    }

    private var scannerFrame: some View {
        ZStack {
            #if os(iOS)
            QRCodeScannerView(
                onScanned: { uri in
                    hasScanned = true
                    viewModel.reviewScannedQRCode(uri)
                }
            )
            .id(scannerSessionId)
            #else
            VStack(spacing: 10) {
                Image(systemName: "qrcode.viewfinder")
                    .font(.system(size: 42))
                    .foregroundStyle(palette.amber)
                Text("相機掃描僅於 iPhone 裝置提供，請切換至「手動輸入」分頁。")
                    .font(.caption)
                    .foregroundStyle(palette.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }
            #endif

            RoundedRectangle(cornerRadius: 16)
                .stroke(palette.amber.opacity(0.75), style: StrokeStyle(lineWidth: 2, dash: [18, 12]))
                .frame(width: 190, height: 190)
                .allowsHitTesting(false)

            VStack {
                Spacer()
                Text("對準 Mac Cajex TUI Remote 視窗中的 QR 碼")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(palette.textPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(palette.canvas.opacity(0.84))
                    .clipShape(Capsule())
                    .padding(.bottom, 12)
            }
            .allowsHitTesting(false)

            if viewModel.isBusy {
                ZStack {
                    palette.canvas.opacity(0.75)
                    VStack(spacing: 8) {
                        ProgressView().tint(palette.amber)
                        Text("正在驗證並配對裝置...")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.textPrimary)
                    }
                }
            } else if hasScanned && !viewModel.didPair {
                ZStack {
                    palette.canvas.opacity(0.75)
                    Button {
                        restartScanner()
                    } label: {
                        Label("重新掃描", systemImage: "qrcode.viewfinder")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(palette.onAmber)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 10)
                            .background(palette.amber)
                            .clipShape(Capsule())
                    }
                }
            }
        }
        .frame(height: 270)
        .background(palette.terminal)
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .stroke(palette.borderStrong, lineWidth: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    private var manualSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("主機 Tailscale 位址（MagicDNS 或 IP）")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.textSecondary)
                TextField(
                    "mac-mini.tailnet.ts.net:41643",
                    text: Binding(
                        get: { viewModel.endpointInput },
                        set: { viewModel.endpointInput = $0 }
                    )
                )
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
                    #endif
                    .autocorrectionDisabled()
                    .font(.subheadline.monospaced())
                    .foregroundStyle(palette.textPrimary)
                    .padding(12)
                    .background(palette.inputBackground)
                    .overlay {
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(
                                viewModel.endpointWarning != nil ? palette.roseBorder : palette.borderHairline,
                                lineWidth: 1
                            )
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                if let warning = viewModel.endpointWarning {
                    Label(warning, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(palette.rose)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("6 位數配對碼（NNN-NNN）")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.textSecondary)
                TextField(
                    "482-910",
                    text: Binding(
                        get: { viewModel.pairingCodeInput },
                        set: { viewModel.updatePairingCode($0) }
                    )
                )
                #if os(iOS)
                .keyboardType(.asciiCapableNumberPad)
                .textInputAutocapitalization(.characters)
                #endif
                .autocorrectionDisabled()
                .multilineTextAlignment(.center)
                .font(.title2.monospaced().bold())
                .foregroundStyle(palette.amber)
                .padding(.vertical, 12)
                .padding(.horizontal, 14)
                .background(palette.inputBackground)
                .overlay {
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(palette.amberBorder, lineWidth: 1)
                }
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("此 iPhone 的顯示名稱")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.textSecondary)
                TextField(
                    "例如：James 的 iPhone",
                    text: Binding(
                        get: { viewModel.deviceNameInput },
                        set: { viewModel.deviceNameInput = $0 }
                    )
                )
                    .font(.subheadline)
                    .foregroundStyle(palette.textPrimary)
                    .padding(12)
                    .background(palette.inputBackground)
                    .overlay {
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(palette.borderHairline, lineWidth: 1)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            Button {
                Task { await viewModel.pair() }
            } label: {
                HStack(spacing: 8) {
                    if viewModel.isBusy {
                        ProgressView().tint(palette.onAmber)
                    } else {
                        Image(systemName: "link")
                        Text("配對並連線")
                    }
                }
                .font(.headline.weight(.bold))
                .foregroundStyle(palette.onAmber)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(viewModel.canSubmit ? palette.amber : palette.amber.opacity(0.35))
                .clipShape(RoundedRectangle(cornerRadius: 13))
            }
            .disabled(!viewModel.canSubmit)

            Text("在 Mac 的 Cajex TUI 開啟 Remote 視窗取得一次性 6 位數配對碼；切勿填寫 login.tailscale.com。")
                .font(.caption)
                .foregroundStyle(palette.textMuted)
                .frame(maxWidth: .infinity, alignment: .center)
                .multilineTextAlignment(.center)
        }
        .padding(14)
        .background(palette.surface)
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .stroke(palette.borderHairline, lineWidth: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func errorCallout(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.octagon.fill")
                .foregroundStyle(palette.rose)
            Text(message)
                .font(.caption)
                .foregroundStyle(palette.textPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(palette.roseSoft)
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .stroke(palette.roseBorder, lineWidth: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func signIn(authURL: URL) async {
        do {
            // Tailscale finishes login on the control plane; the embedded node detects completion by polling.
            _ = try await webAuthenticationSession.authenticate(using: authURL, callbackURLScheme: "cajex")
        } catch ASWebAuthenticationSessionError.canceledLogin {
            return
        } catch {
            viewModel.reportLoginFailure("無法開啟 Tailscale 登入頁：\(error.localizedDescription)")
        }
    }
}
