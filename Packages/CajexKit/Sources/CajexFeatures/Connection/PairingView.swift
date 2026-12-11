import SwiftUI
import CajexDomain

/// Pairing, Tailscale endpoint configuration, Keychain credential lifecycle, and high-risk Daemon shutdown view.
public struct PairingView: View {
    @Bindable private var viewModel: ConnectionViewModel
    @State private var showingQRScanner = false
    @State private var showingStopDaemonConfirm = false
    @State private var showingUnpairConfirm = false

    public init(viewModel: ConnectionViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        Form {
            Section("Tailscale 連線狀態") {
                LabeledContent("目前狀態", value: viewModel.status.displayTitle)
                LabeledContent("行動網路", value: viewModel.lastNetworkSummary)
                Button {
                    Task { await viewModel.refreshConnection(markReconnecting: false, reason: nil) }
                } label: {
                    Label("重新檢查連線", systemImage: "arrow.clockwise")
                }
                .disabled(viewModel.isBusy)
            }

            if let errorMessage = viewModel.errorMessage {
                Section("錯誤提示") {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                        .font(.callout)
                }
            }

            Section("裝置配對（一次性配對碼）") {
                TextField("Daemon 位址 (Tailscale IP 或 MagicDNS)", text: $viewModel.endpointInput)
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
                    #endif
                    .autocorrectionDisabled()

                TextField("一次性配對碼 (例：ABCD-EFGH)", text: $viewModel.pairingCodeInput)
                    #if os(iOS)
                    .textInputAutocapitalization(.characters)
                    #endif
                    .autocorrectionDisabled()

                TextField("裝置名稱", text: $viewModel.deviceNameInput)

                Button {
                    Task { await viewModel.pairManually() }
                } label: {
                    if viewModel.isBusy {
                        ProgressView()
                    } else {
                        Label("送出配對並存入 Keychain", systemImage: "key.fill")
                    }
                }
                .disabled(viewModel.isBusy || viewModel.endpointInput.isEmpty || viewModel.pairingCodeInput.isEmpty)

                #if os(iOS)
                Button {
                    showingQRScanner = true
                } label: {
                    Label("掃描主機配對 QR 碼", systemImage: "qrcode.viewfinder")
                }
                .disabled(viewModel.isBusy)
                #endif
            }

            Section("主機端配對指令參考") {
                Text("1. 啟動內嵌 Tailscale 接收端：\ncajex daemon start --tailscale on\n\n2. 產生一次性配對碼與 QR URI：\ncajex remote pair")
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }

            if viewModel.status.isAuthenticated {
                Section("裝置與高風險控制") {
                    Button(role: .destructive) {
                        showingUnpairConfirm = true
                    } label: {
                        Label("解除配對並清除 Keychain 憑證", systemImage: "trash")
                    }

                    Button(role: .destructive) {
                        showingStopDaemonConfirm = true
                    } label: {
                        Label("停止本機 Cajex Daemon", systemImage: "power")
                    }
                }
            }
        }
        .navigationTitle("連線與配對")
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
        .confirmationDialog(
            "確定要解除此 iPhone 的配對嗎？",
            isPresented: $showingUnpairConfirm,
            titleVisibility: .visible
        ) {
            Button("撤銷裝置並清除本地 Keychain", role: .destructive) {
                Task { await viewModel.unpair(revokeOnDaemon: true) }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("撤銷後必須重新從本機產生配對碼才能再次連線。")
        }
        .confirmationDialog(
            "高風險操作：確定要停止本機 Cajex Daemon？",
            isPresented: $showingStopDaemonConfirm,
            titleVisibility: .visible
        ) {
            Button("確定停止 Daemon", role: .destructive) {
                Task { await viewModel.stopRemoteDaemon() }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("停止後所有執行中的 Agents 與遠端連線都會中斷，必須回到本機才能重新啟動 Daemon。")
        }
    }
}
