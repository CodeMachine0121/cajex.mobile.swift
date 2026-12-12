import SwiftUI
import CajexDomain

/// One Agent as a full-screen terminal: the Agent's PTY rendered by a real terminal emulator, typed into directly.
public struct AgentDetailView: View {
    @State private var viewModel: AgentDetailViewModel
    private let connectionViewModel: ConnectionViewModel
    private let palette = CajexPalette()

    @State private var showingStopConfirm = false

    public init(viewModel: AgentDetailViewModel, connectionViewModel: ConnectionViewModel) {
        self._viewModel = State(initialValue: viewModel)
        self.connectionViewModel = connectionViewModel
    }

    public var body: some View {
        VStack(spacing: 0) {
            terminal
                .overlay(alignment: .top) {
                    noticeOverlay
                }

            if !viewModel.acceptsInput {
                inputUnavailableNote
            }
        }
        .background(palette.terminal.ignoresSafeArea())
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(palette.barBackground, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        #endif
        .toolbar {
            ToolbarItem(placement: .principal) {
                titleView
            }
            ToolbarItem(placement: .primaryAction) {
                HStack(spacing: 14) {
                    Menu {
                        Button {
                            viewModel.setFontSize(viewModel.fontSize + 1)
                        } label: {
                            Label("放大字體", systemImage: "textformat.size.larger")
                        }
                        .disabled(viewModel.fontSize >= viewModel.fontSizeRange.upperBound)
                        Button {
                            viewModel.setFontSize(viewModel.fontSize - 1)
                        } label: {
                            Label("縮小字體", systemImage: "textformat.size.smaller")
                        }
                        .disabled(viewModel.fontSize <= viewModel.fontSizeRange.lowerBound)
                        Divider()
                        Button {
                            Task { await viewModel.reconnectAndStream() }
                        } label: {
                            Label("重建串流與同步快照", systemImage: "arrow.clockwise")
                        }
                    } label: {
                        Image(systemName: "textformat.size")
                            .foregroundStyle(palette.textPrimary)
                    }
                    .accessibilityLabel("終端機選項")

                    if viewModel.agent.status.isLive {
                        Button("停止", role: .destructive) {
                            showingStopConfirm = true
                        }
                        .foregroundStyle(palette.rose)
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

    @ViewBuilder
    private var terminal: some View {
        #if os(iOS)
        AgentTerminalView(
            viewModel: viewModel,
            palette: palette,
            fontSize: viewModel.fontSize,
            acceptsInput: viewModel.acceptsInput
        )
        #else
        palette.terminal
        #endif
    }

    private var titleView: some View {
        VStack(spacing: 1) {
            Text(viewModel.agent.name.isEmpty ? viewModel.agent.agentId : viewModel.agent.name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.textPrimary)
                .lineLimit(1)
            HStack(spacing: 4) {
                CajexStatusDotView(color: viewModel.isStreaming ? palette.emerald : palette.textMuted, size: 6)
                Text(subtitle)
                    .font(.caption2.monospaced())
                    .foregroundStyle(palette.textSecondary)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var subtitle: String {
        let program = viewModel.agent.program.isEmpty ? nil : viewModel.agent.program
        return [viewModel.agent.status.displayLabel, program].compactMap { $0 }.joined(separator: " · ")
    }

    @ViewBuilder
    private var noticeOverlay: some View {
        if let errorMessage = viewModel.errorMessage {
            Text(errorMessage)
                .font(.caption)
                .foregroundStyle(palette.rose)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(palette.surface.opacity(0.95))
                .overlay {
                    Capsule().stroke(palette.roseBorder, lineWidth: 1)
                }
                .clipShape(Capsule())
                .padding(.top, 8)
                .padding(.horizontal, 16)
        } else if let banner = viewModel.statusBanner {
            HStack(spacing: 6) {
                ProgressView().controlSize(.mini).tint(palette.cyan)
                Text(banner)
                    .font(.caption2)
                    .foregroundStyle(palette.cyan)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(palette.surface.opacity(0.95))
            .clipShape(Capsule())
            .padding(.top, 8)
            .allowsHitTesting(false)
        }
    }

    private var inputUnavailableNote: some View {
        HStack {
            Text(viewModel.agent.status.isLive ? "Agent 排隊中 · 啟動後即可輸入" : "Agent 已結束 · 唯讀輸出記錄")
                .font(.caption)
                .foregroundStyle(palette.textMuted)
            Spacer()
            if !viewModel.agent.status.isLive, let code = viewModel.agent.exitCode {
                Text("exit \(code)")
                    .font(.caption.monospaced().weight(.semibold))
                    .foregroundStyle(code == 0 ? palette.emerald : palette.rose)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(palette.surface)
        .overlay(alignment: .top) {
            Rectangle().fill(palette.borderHairline).frame(height: 1)
        }
    }
}
