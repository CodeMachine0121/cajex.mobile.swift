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

            AgentTerminalOutputView(viewModel: viewModel, palette: palette)

            if viewModel.agent.status.acceptsInput {
                composerDock
            } else if viewModel.agent.status.isLive {
                Text("Agent 排隊中 · 啟動後即可輸入")
                    .font(.caption)
                    .foregroundStyle(palette.textMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(palette.surface)
                    .overlay(alignment: .top) {
                        Rectangle().fill(palette.borderHairline).frame(height: 1)
                    }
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

/// Terminal output pane: one lazily rendered row per line inside a single two-axis scroll view, so long lines
/// scroll horizontally together. Follows the latest output only while the user is at the bottom.
/// Kept as its own view so each output flush re-renders only this pane, not the header or composer.
private struct AgentTerminalOutputView: View {
    let viewModel: AgentDetailViewModel
    let palette: CajexPalette

    @State private var fontSize: CGFloat = 13
    @State private var wrapsLines = false
    @State private var isFollowingLatest = true
    @State private var lastScrollOffset: CGFloat = 0
    @State private var viewportSize: CGSize = .zero

    private let bottomAnchorId = "terminal-output-bottom"
    private let fontSizeRange: ClosedRange<CGFloat> = 10...22
    /// Distance from the bottom (pt) that still counts as "at the latest output".
    private let followThreshold: CGFloat = 32

    var body: some View {
        VStack(spacing: 0) {
            outputToolbar
            ScrollViewReader { proxy in
                ScrollView(wrapsLines ? .vertical : [.vertical, .horizontal]) {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if viewModel.outputLines.isEmpty {
                            Text("（尚無輸出，等待 Agent 回應...）")
                                .font(.system(size: fontSize, design: .monospaced))
                                .foregroundStyle(palette.textMuted)
                        }
                        ForEach(viewModel.outputLines) { line in
                            Text(verbatim: line.text.isEmpty ? " " : line.text)
                                .font(.system(size: fontSize, design: .monospaced))
                                .foregroundStyle(palette.textPrimary)
                                .lineLimit(wrapsLines ? nil : 1)
                                .fixedSize(horizontal: !wrapsLines, vertical: true)
                                .frame(maxWidth: wrapsLines ? .infinity : nil, alignment: .leading)
                        }
                        Color.clear
                            .frame(width: 1, height: 1)
                            .id(bottomAnchorId)
                    }
                    .padding(12)
                    .frame(minWidth: viewportSize.width, alignment: .leading)
                    .textSelection(.enabled)
                    .onGeometryChange(for: CGRect.self) { geometry in
                        geometry.frame(in: .scrollView)
                    } action: { contentFrame in
                        let offset = -contentFrame.minY
                        if offset < lastScrollOffset - 2 {
                            // The user dragged upward: stop following so new output does not yank them back down.
                            isFollowingLatest = false
                        }
                        if contentFrame.maxY - viewportSize.height <= followThreshold {
                            isFollowingLatest = true
                        }
                        lastScrollOffset = offset
                    }
                }
                .scrollDismissesKeyboard(.interactively)
                .background(palette.terminal)
                .onGeometryChange(for: CGSize.self) { geometry in
                    geometry.size
                } action: { size in
                    viewportSize = size
                    if isFollowingLatest {
                        proxy.scrollTo(bottomAnchorId, anchor: .bottomLeading)
                    }
                }
                .onChange(of: viewModel.outputRevision) { _, _ in
                    if isFollowingLatest {
                        proxy.scrollTo(bottomAnchorId, anchor: .bottomLeading)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if !isFollowingLatest && !viewModel.outputLines.isEmpty {
                        Button {
                            isFollowingLatest = true
                            withAnimation(.easeOut(duration: 0.2)) {
                                proxy.scrollTo(bottomAnchorId, anchor: .bottomLeading)
                            }
                        } label: {
                            Label("最新輸出", systemImage: "arrow.down.to.line")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(palette.onAmber)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(palette.amber)
                                .clipShape(Capsule())
                        }
                        .padding(12)
                        .accessibilityLabel("跳到最新輸出")
                    }
                }
            }
        }
    }

    private var outputToolbar: some View {
        HStack(spacing: 14) {
            Text("\(viewModel.outputLines.count) 行")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(palette.textMuted)
            Spacer()
            Button {
                wrapsLines.toggle()
            } label: {
                Image(systemName: wrapsLines ? "text.alignleft" : "arrow.left.and.right.text.vertical")
                    .foregroundStyle(wrapsLines ? palette.amber : palette.textSecondary)
            }
            .accessibilityLabel(wrapsLines ? "改為水平捲動長行" : "改為自動換行")
            Button {
                fontSize = max(fontSizeRange.lowerBound, fontSize - 1)
            } label: {
                Image(systemName: "textformat.size.smaller")
                    .foregroundStyle(palette.textSecondary)
            }
            .disabled(fontSize <= fontSizeRange.lowerBound)
            .accessibilityLabel("縮小字體")
            Button {
                fontSize = min(fontSizeRange.upperBound, fontSize + 1)
            } label: {
                Image(systemName: "textformat.size.larger")
                    .foregroundStyle(palette.textSecondary)
            }
            .disabled(fontSize >= fontSizeRange.upperBound)
            .accessibilityLabel("放大字體")
        }
        .font(.subheadline)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(palette.terminal)
        .overlay(alignment: .bottom) {
            Rectangle().fill(palette.borderHairline).frame(height: 1)
        }
    }
}
