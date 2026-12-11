import SwiftUI
import CajexDomain

public struct AgentDetailView: View {
    @Bindable private var viewModel: AgentDetailViewModel
    private let connectionViewModel: ConnectionViewModel

    @State private var showingStopConfirm = false

    public init(viewModel: AgentDetailViewModel, connectionViewModel: ConnectionViewModel) {
        self.viewModel = viewModel
        self.connectionViewModel = connectionViewModel
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                AgentStatusBadge(status: viewModel.agent.status)
                if !viewModel.agent.program.isEmpty {
                    Text(viewModel.agent.program)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if viewModel.isStreaming {
                    Label("即時串流中", systemImage: "dot.radiowaves.left.and.right")
                        .font(.caption)
                        .foregroundStyle(.green)
                }
                Button {
                    Task { await viewModel.reconnectAndStream() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .accessibilityLabel("重建串流與同步快照")
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial)

            if let banner = viewModel.statusBanner {
                Text(banner)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 4)
            }

            if let errorMessage = viewModel.errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .padding(.horizontal)
                    .padding(.vertical, 6)
            }

            ScrollViewReader { proxy in
                ScrollView {
                    Text(viewModel.outputText.isEmpty ? "（尚無輸出，等待 Agent 回應...）" : viewModel.outputText)
                        .font(.system(.caption, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .textSelection(.enabled)
                        .id("output-bottom")
                }
                .background(Color.black.opacity(0.04))
                .onChange(of: viewModel.outputText.count) { _, _ in
                    proxy.scrollTo("output-bottom", anchor: .bottom)
                }
            }

            if viewModel.agent.status.isLive {
                Divider()
                VStack(spacing: 8) {
                    // Quick confirmation buttons for mobile convenience (never auto-retried).
                    HStack(spacing: 8) {
                        Text("快速回覆：")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Button("y + Enter") {
                            Task { await viewModel.sendTextInput(overrideText: "y", appendNewline: true) }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(viewModel.isSendingInput)

                        Button("n + Enter") {
                            Task { await viewModel.sendTextInput(overrideText: "n", appendNewline: true) }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(viewModel.isSendingInput)

                        Button("Enter") {
                            Task { await viewModel.sendTextInput(overrideText: "", appendNewline: true) }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(viewModel.isSendingInput)

                        Spacer()
                    }

                    HStack(spacing: 8) {
                        TextField("輸入指令或回覆內容...", text: $viewModel.inputText)
                            .textFieldStyle(.roundedBorder)
                            #if os(iOS)
                            .textInputAutocapitalization(.never)
                            #endif
                            .autocorrectionDisabled()
                            .disabled(viewModel.isSendingInput)

                        Button {
                            Task { await viewModel.sendTextInput() }
                        } label: {
                            if viewModel.isSendingInput {
                                ProgressView()
                            } else {
                                Image(systemName: "paperplane.fill")
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(viewModel.isSendingInput || viewModel.inputText.isEmpty)
                    }
                }
                .padding(10)
            }
        }
        .navigationTitle(viewModel.agent.name.isEmpty ? viewModel.agent.agentId : viewModel.agent.name)
        .toolbar {
            if viewModel.agent.status.isLive {
                ToolbarItem(placement: .destructiveAction) {
                    Button("停止", role: .destructive) {
                        showingStopConfirm = true
                    }
                }
            }
        }
        .task(id: connectionViewModel.reconnectEpoch) {
            await viewModel.reconnectAndStream()
        }
        .onDisappear {
            viewModel.stopStreaming()
        }
        .confirmationDialog(
            "確定要停止執行中的 Agent？",
            isPresented: $showingStopConfirm,
            titleVisibility: .visible
        ) {
            Button("確定停止 Agent", role: .destructive) {
                Task { await viewModel.stopAgent() }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("停止後此 Agent 會立即終止，未完成的工作需重新啟動才能繼續。")
        }
    }
}
