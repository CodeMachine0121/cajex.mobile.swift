import SwiftUI
import CajexDomain

/// Agent live output streaming & thumb-friendly interactive control view.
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
            statusHeaderBar

            if let banner = viewModel.statusBanner {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini).tint(palette.cyan)
                    Text(banner)
                        .font(.caption2)
                        .foregroundStyle(palette.cyan)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
                .background(palette.cyanSoft)
            }

            if let errorMessage = viewModel.errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(palette.rose)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(palette.roseSoft)
            }

            ScrollViewReader { proxy in
                ScrollView {
                    Text(viewModel.outputText.isEmpty ? "（尚無輸出，等待 Agent 回應...）" : viewModel.outputText)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(viewModel.outputText.isEmpty ? palette.textMuted : palette.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .textSelection(.enabled)
                        .id("output-bottom")
                }
                .background(palette.terminal)
                .onChange(of: viewModel.outputText.count) { _, _ in
                    proxy.scrollTo("output-bottom", anchor: .bottom)
                }
            }

            if viewModel.agent.status.isLive {
                composerDock
            } else {
                HStack {
                    Text("Agent 已結束 · 唯讀輸出記錄")
                        .font(.caption)
                        .foregroundStyle(palette.textMuted)
                    Spacer()
                    if let code = viewModel.agent.exitCode {
                        Text("exit \(code)")
                            .font(.caption.monospaced().weight(.semibold))
                            .foregroundStyle(code == 0 ? palette.emerald : palette.rose)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(palette.surface)
                .overlay(alignment: .top) {
                    Rectangle().fill(palette.borderHairline).frame(height: 1)
                }
            }
        }
        .background(palette.terminal.ignoresSafeArea())
        .navigationTitle(viewModel.agent.name.isEmpty ? viewModel.agent.agentId : viewModel.agent.name)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(palette.barBackground, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                HStack(spacing: 12) {
                    Button {
                        Task { await viewModel.reconnectAndStream() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .foregroundStyle(palette.textPrimary)
                    }
                    .accessibilityLabel("重建串流與同步快照")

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

    private var statusHeaderBar: some View {
        HStack(spacing: 8) {
            AgentStatusBadge(status: viewModel.agent.status)
            if !viewModel.agent.program.isEmpty {
                CajexPillView(
                    viewModel.agent.program,
                    foreground: palette.textSecondary,
                    background: palette.pillNeutral,
                    isMonospaced: true
                )
            }
            if !viewModel.agent.role.isEmpty {
                CajexPillView(
                    viewModel.agent.role,
                    foreground: palette.textSecondary,
                    background: palette.pillNeutral
                )
            }
            Spacer()
            if viewModel.isStreaming {
                HStack(spacing: 5) {
                    CajexStatusDotView(color: palette.emerald, size: 6)
                    Text("即時串流中")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(palette.emerald)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(palette.surface)
        .overlay(alignment: .bottom) {
            Rectangle().fill(palette.borderHairline).frame(height: 1)
        }
    }

    private var composerDock: some View {
        VStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    quickKeyButton(
                        title: "✓ Approve (y)",
                        foreground: palette.emerald,
                        background: palette.emeraldSoft,
                        border: palette.emeraldBorder
                    ) {
                        Task { await viewModel.sendTextInput(overrideText: "y", appendNewline: true) }
                    }

                    quickKeyButton(
                        title: "✕ Reject (n)",
                        foreground: palette.textPrimary,
                        background: palette.surfaceElevated,
                        border: palette.borderHairline
                    ) {
                        Task { await viewModel.sendTextInput(overrideText: "n", appendNewline: true) }
                    }

                    quickKeyButton(
                        title: "Enter ↵",
                        foreground: palette.textPrimary,
                        background: palette.surfaceElevated,
                        border: palette.borderHairline
                    ) {
                        Task { await viewModel.sendTextInput(overrideText: "", appendNewline: true) }
                    }

                    quickKeyButton(
                        title: "Ctrl+C",
                        foreground: palette.rose,
                        background: palette.roseSoft,
                        border: palette.roseBorder
                    ) {
                        Task { await viewModel.sendControlC() }
                    }

                    quickKeyButton(
                        title: "⏹ Stop",
                        foreground: palette.rose,
                        background: palette.roseSoft,
                        border: palette.roseBorder
                    ) {
                        showingStopConfirm = true
                    }
                }
            }

            HStack(spacing: 8) {
                TextField(
                    "輸入指令或回覆給 \(viewModel.agent.name)...",
                    text: Binding(
                        get: { viewModel.inputText },
                        set: { viewModel.inputText = $0 }
                    )
                )
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    .autocorrectionDisabled()
                    .font(.subheadline)
                    .foregroundStyle(palette.textPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(palette.inputBackground)
                    .overlay {
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(palette.borderHairline, lineWidth: 1)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .disabled(viewModel.isSendingInput)
                    .onSubmit {
                        if !viewModel.inputText.isEmpty && !viewModel.isSendingInput {
                            Task { await viewModel.sendTextInput() }
                        }
                    }

                Button {
                    Task { await viewModel.sendTextInput() }
                } label: {
                    Group {
                        if viewModel.isSendingInput {
                            ProgressView().controlSize(.small).tint(palette.onAmber)
                        } else {
                            Image(systemName: "arrow.up")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(palette.onAmber)
                        }
                    }
                    .frame(width: 40, height: 40)
                    .background(
                        viewModel.isSendingInput || viewModel.inputText.isEmpty
                            ? palette.amber.opacity(0.35)
                            : palette.amber
                    )
                    .clipShape(Circle())
                }
                .disabled(viewModel.isSendingInput || viewModel.inputText.isEmpty)
                .accessibilityLabel("送出輸入")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(palette.surface)
        .overlay(alignment: .top) {
            Rectangle().fill(palette.borderHairline).frame(height: 1)
        }
    }

    private func quickKeyButton(
        title: String,
        foreground: Color,
        background: Color,
        border: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.monospaced().weight(.bold))
                .foregroundStyle(foreground)
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(background)
                .overlay {
                    Capsule().stroke(border, lineWidth: 1)
                }
                .clipShape(Capsule())
        }
        .disabled(viewModel.isSendingInput)
    }
}
