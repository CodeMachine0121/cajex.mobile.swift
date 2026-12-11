import SwiftUI
import CajexDomain

/// Connections home / management: 4-state banner status, embedded Tailscale node status, every saved host
/// connection (tap to switch, swipe to delete) and the prominent "新增連線" button.
public struct ConnectionsHomeView: View {
    @Bindable private var viewModel: ConnectionViewModel
    private let addConnectionViewModelFactory: () -> AddConnectionViewModel
    private let onPaired: () -> Void

    @State private var showingAddConnection = false
    @State private var pendingDeletion: SavedConnectionDto?
    @State private var showingStopDaemonConfirm = false

    public init(
        viewModel: ConnectionViewModel,
        addConnectionViewModelFactory: @escaping () -> AddConnectionViewModel,
        onPaired: @escaping () -> Void
    ) {
        self.viewModel = viewModel
        self.addConnectionViewModelFactory = addConnectionViewModelFactory
        self.onPaired = onPaired
    }

    public var body: some View {
        List {
            Section("連線狀態") {
                LabeledContent("目前狀態", value: viewModel.status.displayTitle)
                LabeledContent("行動網路", value: viewModel.lastNetworkSummary)
                TailscaleNodeStatusView(status: viewModel.tailscaleStatus)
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

            if let noticeMessage = viewModel.noticeMessage {
                Section {
                    Text(noticeMessage)
                        .foregroundStyle(.secondary)
                        .font(.callout)
                }
            }

            Section("已儲存的主機連線") {
                if viewModel.connections.isEmpty {
                    ContentUnavailableView(
                        "尚無連線",
                        systemImage: "network.slash",
                        description: Text("點選右上角 + 新增 Mac 上的 Cajex 主機。")
                    )
                } else {
                    ForEach(viewModel.connections) { connection in
                        Button {
                            Task { await viewModel.activate(connectionId: connection.connectionId) }
                        } label: {
                            ConnectionRowView(connection: connection, status: viewModel.status)
                        }
                        .buttonStyle(.plain)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                pendingDeletion = connection
                            } label: {
                                Label("刪除", systemImage: "trash")
                            }
                        }
                        .contextMenu {
                            Button(role: .destructive) {
                                pendingDeletion = connection
                            } label: {
                                Label("刪除連線", systemImage: "trash")
                            }
                        }
                    }
                }

                Button {
                    showingAddConnection = true
                } label: {
                    Label("新增連線", systemImage: "plus.circle.fill")
                        .font(.body.weight(.semibold))
                }
                .disabled(viewModel.isBusy)
            }

            if viewModel.status.isAuthenticated {
                Section("高風險控制") {
                    Button(role: .destructive) {
                        showingStopDaemonConfirm = true
                    } label: {
                        Label("停止本機 Cajex Daemon", systemImage: "power")
                    }
                }
            }
        }
        .navigationTitle("連線")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showingAddConnection = true
                } label: {
                    Label("新增連線", systemImage: "plus")
                }
                .disabled(viewModel.isBusy)
            }
        }
        .sheet(isPresented: $showingAddConnection) {
            AddConnectionView(viewModel: addConnectionViewModelFactory()) {
                showingAddConnection = false
                onPaired()
            }
        }
        .confirmationDialog(
            "確定要刪除這個連線嗎？",
            isPresented: Binding(
                get: { pendingDeletion != nil },
                set: { if !$0 { pendingDeletion = nil } }
            ),
            titleVisibility: .visible,
            presenting: pendingDeletion
        ) { connection in
            Button("撤銷裝置並刪除連線", role: .destructive) {
                Task { await viewModel.delete(connectionId: connection.connectionId) }
            }
            Button("取消", role: .cancel) {}
        } message: { connection in
            Text("將通知 \(connection.host) 撤銷此 iPhone，並清除 Keychain 中的憑證；之後必須重新產生配對碼才能再次連線。")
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
