import SwiftUI
import CajexDomain

/// Mobile Unified Diff Viewer backed by `ChangeService/GetFileChange`, `MarkViewed`, and `UnmarkViewed`.
/// Read-only: it shows code changes and never offers operations that change repository state.
public struct FileDiffView: View {
    @State private var viewModel: FileDiffViewModel
    /// Base code size follows Dynamic Type (relative to `.footnote`); the reader can nudge it with A− / A+.
    @ScaledMetric(relativeTo: .footnote) private var baseCodeFontSize: CGFloat = 13
    private let palette = CajexPalette()

    public init(viewModel: FileDiffViewModel) {
        self._viewModel = State(initialValue: viewModel)
    }

    public var body: some View {
        VStack(spacing: 0) {
            pathAndStatsHeader

            if let errorMessage = viewModel.errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(palette.rose)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(palette.roseSoft)
            }

            diffContentArea

            navigationFooter
        }
        .background(palette.terminal.ignoresSafeArea())
        .navigationTitle(currentFileName)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(palette.barBackground, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Toggle(isOn: Binding(
                        get: { viewModel.isLineWrapEnabled },
                        set: { _ in viewModel.toggleLineWrap() }
                    )) {
                        Label("自動換行", systemImage: "text.word.spacing")
                    }
                    Button {
                        viewModel.increaseFontSize()
                    } label: {
                        Label("放大字體", systemImage: "textformat.size.larger")
                    }
                    .disabled(!viewModel.canIncreaseFontSize)
                    Button {
                        viewModel.decreaseFontSize()
                    } label: {
                        Label("縮小字體", systemImage: "textformat.size.smaller")
                    }
                    .disabled(!viewModel.canDecreaseFontSize)
                    Button {
                        viewModel.resetFontSize()
                    } label: {
                        Label("預設字體大小", systemImage: "arrow.counterclockwise")
                    }
                    .disabled(viewModel.fontSizeStep == 0)
                } label: {
                    Image(systemName: "textformat.size")
                        .foregroundStyle(palette.textPrimary)
                }
                .accessibilityLabel("顯示設定")
            }
            if let file = viewModel.currentFile {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        Task { await viewModel.toggleViewed() }
                    } label: {
                        Image(systemName: file.isViewed ? "checkmark.circle.fill" : "circle")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(file.isViewed ? palette.emerald : palette.textPrimary)
                    }
                    .disabled(viewModel.isTogglingViewed)
                    .accessibilityLabel(file.isViewed ? "取消已閱" : "標記為已閱")
                }
            }
        }
        .task(id: viewModel.currentFile?.path ?? "") {
            await viewModel.loadCurrentDiff()
        }
    }

    private var currentFileName: String {
        guard let path = viewModel.currentFile?.path else { return "Diff" }
        return URL(fileURLWithPath: path).lastPathComponent
    }

    private var pathAndStatsHeader: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let file = viewModel.currentFile {
                HStack(spacing: 8) {
                    Text(file.path)
                        .font(.caption2.monospaced())
                        .foregroundStyle(palette.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    if !file.isBinary {
                        HStack(spacing: 5) {
                            Text("+\(file.addedLines)")
                                .foregroundStyle(palette.emerald)
                            Text("-\(file.removedLines)")
                                .foregroundStyle(palette.rose)
                        }
                        .font(.caption2.monospaced().weight(.bold))
                    } else {
                        CajexPillView("BIN", foreground: palette.textSecondary, background: palette.pillNeutral, isMonospaced: true)
                    }
                    Text("\(viewModel.currentIndex + 1)/\(max(1, viewModel.files.count))")
                        .font(.caption2.monospaced())
                        .foregroundStyle(palette.textMuted)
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

    @ViewBuilder
    private var diffContentArea: some View {
        if viewModel.isLoading {
            VStack(spacing: 10) {
                ProgressView().tint(palette.amber)
                Text("載入 Unified Diff...")
                    .font(.caption)
                    .foregroundStyle(palette.textSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette.terminal)
        } else if let change = viewModel.fileChange {
            if change.file.isBinary {
                placeholderState(
                    icon: "doc.zipper",
                    title: "二進位檔案變更",
                    subtitle: "無法以文字形式呈現二進位檔案的 Diff 內容。"
                )
            } else if change.linesWithheld {
                VStack(spacing: 12) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 32))
                        .foregroundStyle(palette.amber)
                    Text("此檔案變更行數較多（> 5000 行）")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(palette.textPrimary)
                    Text("為節省行動網路流量，Daemon 預設暫不傳送完整內容。")
                        .font(.caption)
                        .foregroundStyle(palette.textSecondary)
                        .multilineTextAlignment(.center)
                    Button {
                        Task { await viewModel.loadCurrentDiff(includeLarge: true) }
                    } label: {
                        Text("仍要載入完整 Diff")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(palette.onAmber)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 10)
                            .background(palette.amber)
                            .clipShape(RoundedRectangle(cornerRadius: 11))
                    }
                }
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(palette.terminal)
            } else if change.sections.isEmpty {
                placeholderState(
                    icon: "checkmark.seal",
                    title: "沒有文字差異區段",
                    subtitle: "可能為僅重新命名、權限變更或空檔案。"
                )
            } else {
                diffLines(change)
            }
        } else {
            placeholderState(
                icon: "doc.plaintext",
                title: "尚未載入檔案內容",
                subtitle: "請稍候或重新載入。"
            )
        }
    }

    /// Code lines of every hunk. Without wrapping, each hunk is one horizontal scroll area so all of its lines
    /// move together while the line-number gutter stays pinned on the left; with wrapping, rows are fully lazy.
    private func diffLines(_ change: FileChangeDto) -> some View {
        let metrics = DiffMetrics(
            fontSize: min(28, max(9, baseCodeFontSize + CGFloat(viewModel.fontSizeStep))),
            maxLineNumber: change.sections.reduce(Int32(0)) { partial, section in
                max(partial, section.oldStart + section.oldCount, section.newStart + section.newCount)
            }
        )
        return GeometryReader { proxy in
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(change.sections.enumerated()), id: \.offset) { _, section in
                        Text(verbatim: section.hunkHeader)
                            .font(.system(size: metrics.fontSize * 0.85, design: .monospaced).weight(.semibold))
                            .foregroundStyle(palette.cyan)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(palette.diffFold)

                        if viewModel.isLineWrapEnabled {
                            ForEach(Array(section.lines.enumerated()), id: \.offset) { _, line in
                                let style = lineStyle(line)
                                HStack(alignment: .firstTextBaseline, spacing: 0) {
                                    gutterCell(style, metrics: metrics)
                                    codeText(line, style: style, metrics: metrics)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.trailing, 8)
                                }
                                .frame(minHeight: metrics.rowHeight)
                                .background(style.background)
                            }
                        } else {
                            HStack(alignment: .top, spacing: 0) {
                                VStack(spacing: 0) {
                                    ForEach(Array(section.lines.enumerated()), id: \.offset) { _, line in
                                        gutterCell(lineStyle(line), metrics: metrics)
                                            .frame(height: metrics.rowHeight)
                                            .background(lineStyle(line).background)
                                    }
                                }
                                .overlay(alignment: .trailing) {
                                    Rectangle().fill(palette.borderHairline).frame(width: 1)
                                }

                                ScrollView(.horizontal) {
                                    VStack(alignment: .leading, spacing: 0) {
                                        ForEach(Array(section.lines.enumerated()), id: \.offset) { _, line in
                                            let style = lineStyle(line)
                                            codeText(line, style: style, metrics: metrics)
                                                .lineLimit(1)
                                                .fixedSize(horizontal: true, vertical: false)
                                                .padding(.horizontal, 6)
                                                .frame(
                                                    minWidth: max(0, proxy.size.width - metrics.gutterWidth - 1),
                                                    maxWidth: .infinity,
                                                    minHeight: metrics.rowHeight,
                                                    maxHeight: metrics.rowHeight,
                                                    alignment: .leading
                                                )
                                                .background(style.background)
                                        }
                                    }
                                }
                                .scrollIndicators(.visible)
                            }
                        }
                    }
                }
                .padding(.bottom, 16)
            }
            .background(palette.terminal)
        }
    }

    private func gutterCell(_ style: DiffLineStyle, metrics: DiffMetrics) -> some View {
        HStack(spacing: 0) {
            Text(verbatim: style.lineNumber)
                .foregroundStyle(palette.textMuted)
                .frame(maxWidth: .infinity, alignment: .trailing)
            Text(verbatim: style.sign)
                .foregroundStyle(style.textColor)
                .fontWeight(.bold)
                .frame(width: metrics.characterWidth * 1.6)
        }
        .font(.system(size: metrics.fontSize * 0.85, design: .monospaced))
        .frame(width: metrics.gutterWidth)
    }

    private func codeText(_ line: DiffLineDto, style: DiffLineStyle, metrics: DiffMetrics) -> some View {
        Text(verbatim: line.text.isEmpty ? " " : line.text.replacingOccurrences(of: "\t", with: "    "))
            .font(.system(size: metrics.fontSize, design: .monospaced))
            .foregroundStyle(style.textColor)
    }

    private func lineStyle(_ line: DiffLineDto) -> DiffLineStyle {
        switch line.kind {
        case .added:
            return DiffLineStyle(
                sign: "+",
                lineNumber: line.newNumber > 0 ? "\(line.newNumber)" : "",
                background: palette.diffAddSoft,
                textColor: palette.diffAddText
            )
        case .removed:
            return DiffLineStyle(
                sign: "-",
                lineNumber: line.oldNumber > 0 ? "\(line.oldNumber)" : "",
                background: palette.diffRemSoft,
                textColor: palette.diffRemText
            )
        case .unchanged, .unknown:
            let resolved = line.newNumber > 0 ? line.newNumber : line.oldNumber
            return DiffLineStyle(
                sign: " ",
                lineNumber: resolved > 0 ? "\(resolved)" : "",
                background: Color.clear,
                textColor: palette.textPrimary.opacity(0.9)
            )
        }
    }

    private var navigationFooter: some View {
        HStack(spacing: 10) {
            Button {
                viewModel.goToPrevious()
            } label: {
                Label("上一個檔案", systemImage: "chevron.left")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(viewModel.canGoPrevious ? palette.textPrimary : palette.textMuted)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(palette.surfaceElevated)
                    .overlay {
                        RoundedRectangle(cornerRadius: 11)
                            .stroke(palette.borderHairline, lineWidth: 1)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 11))
            }
            .disabled(!viewModel.canGoPrevious)

            Button {
                viewModel.goToNext()
            } label: {
                HStack(spacing: 4) {
                    Text("下一個檔案")
                    Image(systemName: "chevron.right")
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(viewModel.canGoNext ? palette.textPrimary : palette.textMuted)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(palette.surfaceElevated)
                .overlay {
                    RoundedRectangle(cornerRadius: 11)
                        .stroke(palette.borderHairline, lineWidth: 1)
                }
                .clipShape(RoundedRectangle(cornerRadius: 11))
            }
            .disabled(!viewModel.canGoNext)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(palette.surface)
        .overlay(alignment: .top) {
            Rectangle().fill(palette.borderHairline).frame(height: 1)
        }
    }

    private func placeholderState(icon: String, title: String, subtitle: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 32))
                .foregroundStyle(palette.textMuted)
            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(palette.textPrimary)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(palette.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.terminal)
    }
}

/// Presentation of one diff line: gutter number, +/- sign and colors.
private struct DiffLineStyle {
    let sign: String
    let lineNumber: String
    let background: Color
    let textColor: Color
}

/// Layout metrics shared by every row so the pinned gutter and the scrolling code column stay aligned.
private struct DiffMetrics {
    let fontSize: CGFloat
    let maxLineNumber: Int32

    /// Approximate advance of one SF Mono glyph at `fontSize`.
    var characterWidth: CGFloat {
        fontSize * 0.6
    }

    var rowHeight: CGFloat {
        (fontSize * 1.5).rounded(.up)
    }

    var gutterWidth: CGFloat {
        let digits = CGFloat(max(2, String(maxLineNumber).count))
        return digits * characterWidth * 0.85 + characterWidth * 1.6 + 6
    }
}
