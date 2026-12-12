import SwiftUI
import CajexDomain

/// Mobile Unified Diff Viewer backed by `ChangeService/GetFileChange`, `MarkViewed`, and `UnmarkViewed`.
public struct FileDiffView: View {
    @Bindable private var viewModel: FileDiffViewModel
    private let palette = CajexPalette()

    public init(viewModel: FileDiffViewModel) {
        self.viewModel = viewModel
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
        #endif
        .toolbar {
            if let file = viewModel.currentFile {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        Task { await viewModel.toggleViewed() }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: file.isViewed ? "checkmark.circle.fill" : "circle")
                            Text(file.isViewed ? "已閱" : "標記已閱")
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(file.isViewed ? palette.emerald : palette.textPrimary)
                    }
                    .disabled(viewModel.isTogglingViewed)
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
                ScrollView(.vertical) {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(change.sections.enumerated()), id: \.offset) { _, section in
                            Text(section.hunkHeader)
                                .font(.caption2.monospaced().weight(.semibold))
                                .foregroundStyle(palette.cyan)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(palette.diffFold)

                            ScrollView(.horizontal, showsIndicators: true) {
                                LazyVStack(alignment: .leading, spacing: 0) {
                                    ForEach(Array(section.lines.enumerated()), id: \.offset) { _, line in
                                        diffLineRow(line)
                                    }
                                }
                                .frame(minWidth: 360, alignment: .leading)
                            }
                        }
                    }
                    .padding(.bottom, 16)
                }
                .background(palette.terminal)
            }
        } else {
            placeholderState(
                icon: "doc.plaintext",
                title: "尚未載入檔案內容",
                subtitle: "請稍候或重新載入。"
            )
        }
    }

    private func diffLineRow(_ line: DiffLineDto) -> some View {
        let sign: String
        let rowBackground: Color
        let textColor: Color
        let lineNumber: String

        switch line.kind {
        case .added:
            sign = "+"
            rowBackground = palette.diffAddSoft
            textColor = palette.diffAddText
            lineNumber = line.newNumber > 0 ? "\(line.newNumber)" : ""
        case .removed:
            sign = "-"
            rowBackground = palette.diffRemSoft
            textColor = palette.diffRemText
            lineNumber = line.oldNumber > 0 ? "\(line.oldNumber)" : ""
        case .unchanged, .unknown:
            sign = " "
            rowBackground = Color.clear
            textColor = palette.textPrimary.opacity(0.9)
            let resolved = line.newNumber > 0 ? line.newNumber : line.oldNumber
            lineNumber = resolved > 0 ? "\(resolved)" : ""
        }

        return HStack(alignment: .top, spacing: 0) {
            Text(lineNumber)
                .font(.caption2.monospaced())
                .foregroundStyle(palette.textMuted)
                .frame(width: 42, alignment: .trailing)
                .padding(.trailing, 8)

            Text(sign)
                .font(.caption.monospaced().weight(.bold))
                .foregroundStyle(textColor)
                .frame(width: 14, alignment: .center)

            Text(line.text.isEmpty ? " " : line.text)
                .font(.caption.monospaced())
                .foregroundStyle(textColor)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.trailing, 16)
        }
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(rowBackground)
    }

    private var navigationFooter: some View {
        HStack(spacing: 10) {
            Button {
                Task { await viewModel.goToPrevious() }
            } label: {
                Label("上一個檔案", systemImage: "chevron.left")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(viewModel.canGoPrevious ? palette.textPrimary : palette.textMuted)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(palette.surfaceElevated)
                    .overlay {
                        RoundedRectangle(cornerRadius: 11)
                            .stroke(palette.borderHairline, lineWidth: 1)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 11))
            }
            .disabled(!viewModel.canGoPrevious || viewModel.isLoading)

            Button {
                Task { await viewModel.goToNext() }
            } label: {
                HStack(spacing: 4) {
                    Text("下一個檔案")
                    Image(systemName: "chevron.right")
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(viewModel.canGoNext ? palette.textPrimary : palette.textMuted)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(palette.surfaceElevated)
                .overlay {
                    RoundedRectangle(cornerRadius: 11)
                        .stroke(palette.borderHairline, lineWidth: 1)
                }
                .clipShape(RoundedRectangle(cornerRadius: 11))
            }
            .disabled(!viewModel.canGoNext || viewModel.isLoading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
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
