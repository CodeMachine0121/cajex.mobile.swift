import SwiftUI
import AuthenticationServices
import CajexDomain

/// "新增連線" sheet: sign into the tailnet inside the app, then redeem the short pairing code over the embedded channel.
public struct AddConnectionView: View {
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @Environment(\.dismiss) private var dismiss
    @Bindable private var viewModel: AddConnectionViewModel
    private let onPaired: () -> Void

    @State private var showingQRScanner = false

    public init(viewModel: AddConnectionViewModel, onPaired: @escaping () -> Void) {
        self.viewModel = viewModel
        self.onPaired = onPaired
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section("Tailscale 網路") {
                    TailscaleNodeStatusView(status: viewModel.tailscaleStatus)
                    if let authURL = viewModel.tailscaleStatus.authURL {
                        Button {
                            Task { await signIn(authURL: authURL) }
                        } label: {
                            Label("登入 Tailscale 網路", systemImage: "person.badge.key.fill")
                        }
                    }
                }

                if let errorMessage = viewModel.errorMessage {
                    Section("錯誤提示") {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                            .font(.callout)
                    }
                }

                Section("配對主機") {
                    TextField("主機 Tailscale 位址 (IP 或 MagicDNS)", text: $viewModel.endpointInput)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        #endif
                        .autocorrectionDisabled()

                    TextField("配對碼 (例：123-456)", text: $viewModel.pairingCodeInput)
                        #if os(iOS)
                        .keyboardType(.asciiCapableNumberPad)
                        .textInputAutocapitalization(.characters)
                        #endif
                        .autocorrectionDisabled()
                        .font(.title3.monospaced())

                    TextField("此 iPhone 的名稱", text: $viewModel.deviceNameInput)

                    #if os(iOS)
                    Button {
                        showingQRScanner = true
                    } label: {
                        Label("掃描 QR 碼", systemImage: "qrcode.viewfinder")
                    }
                    .disabled(viewModel.isBusy)
                    #endif
                }

                Section {
                    Button {
                        Task { await viewModel.pair() }
                    } label: {
                        if viewModel.isBusy {
                            ProgressView()
                        } else {
                            Label("配對並連線", systemImage: "link")
                                .font(.body.weight(.semibold))
                        }
                    }
                    .disabled(!viewModel.canSubmit)
                } footer: {
                    Text("在 Mac 的 Cajex TUI 開啟 Remote 視窗，輸入畫面上顯示的 6 位數配對碼（NNN-NNN）。")
                }
            }
            .navigationTitle("新增連線")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
            #if os(iOS)
            .sheet(isPresented: $showingQRScanner) {
                QRCodeScannerView(
                    onScanned: { uri in
                        showingQRScanner = false
                        Task { await viewModel.pairFromQRCode(uri) }
                    },
                    onCancel: {
                        showingQRScanner = false
                    }
                )
            }
            #endif
            .onChange(of: viewModel.didPair) { _, didPair in
                if didPair { onPaired() }
            }
        }
    }

    private func signIn(authURL: URL) async {
        do {
            // Tailscale finishes the login on the control plane; the embedded node detects it by polling,
            // so the web session simply ends when the user closes it.
            _ = try await webAuthenticationSession.authenticate(using: authURL, callbackURLScheme: "cajex")
        } catch ASWebAuthenticationSessionError.canceledLogin {
            return
        } catch {
            viewModel.reportLoginFailure("無法開啟 Tailscale 登入頁：\(error.localizedDescription)")
        }
    }
}
