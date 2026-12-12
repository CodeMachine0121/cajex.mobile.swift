import SwiftUI
import CajexDomain

/// Tab 2 — Review / Changes: Worktree picker, review progress bar, changed file list with one-tap Viewed toggle,
/// push Unified Diff Viewer, and confirmed Merge / Remove Worktree actions.
public struct ChangesSummaryView: View {
    public enum ReviewFilter: String, CaseIterable, Sendable {
        case all = "全部"
        case unviewed = "僅未閱"
    }

    private struct FileDiffRoute: Hashable, Sendable {
        let worktree: WorktreeDto
        let files: [ChangedFileSummaryDto]
        let initialIndex: Int
    }

    private let viewModel: ChangesViewModel
    private let connectionViewModel: ConnectionViewModel
    private let palette = CajexPalette()

    @State private var reviewFilter: ReviewFilter = .all
    @State private var pendingMergeWorktree: WorktreeDto?
    @State private var pendingRemoveWorktree: WorktreeDto?

    public init(viewModel: ChangesViewModel, connectionViewModel: ConnectionViewModel) {
        self.viewModel = viewModel
        self.connectionViewModel = connectionViewModel
    }

    public var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let feedback = viewModel.feedbackMessage {
                        bannerCard(feedback, isError: false)
                    }
                    if let errorMessage = viewModel.errorMessage {
                        bannerCard(errorMessage, isError: true)
                    }

                    if !connectionViewModel.status.isAuthenticated {
                        emptyCard(
                            icon: "lock.shield",
                            title: "尚未連線至 Daemon",
                            subtitle: "連線後即可審閱 Worktree 變更與 Diff。"
                        )
                    } else if viewModel.project == nil {
                        emptyCard(
                            icon: "folder.badge.questionmark",
                            title: "尚未選擇專案",
                            subtitle: "請從頂部專案切換列選擇要審閱變更的專案。"
                        )
                    } else if viewModel.isLoading && viewModel.worktrees.isEmpty {
                        HStack {
                            Spacer()
                            ProgressView().tint(palette.amber)
                            Spacer()
                        }
                        .padding(.vertical, 36)
                    } else if viewModel.worktrees.isEmpty {
                        emptyCard(
                            icon: "sparkles",
                            title: "目前沒有活動中的 Worktree",
                            subtitle: "當 Agent 在獨立 Worktree 修改檔案後，變更會自動顯示在此。"
                        )
                    } else {
                        worktreePickerStrip

                        if let worktree = viewModel.selectedWorktree {
                            worktreeSummaryCard(worktree: worktree, summary: viewModel.selectedSummary)
                            changedFilesSection(worktree: worktree, summary: viewModel.selectedSummary)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(palette.canvas)
            .refreshable {
                await viewModel.reload()
            }

            if let worktree = viewModel.selectedWorktree, connectionViewModel.status.isAuthenticated {
                stickyActionFooter(worktree: worktree)
            }
        }
        .background(palette.canvas.ignoresSafeArea())
        .navigationDestination(for: FileDiffRoute.self) { route in
            if let diffVM = viewModel.makeFileDiffViewModel(
                worktree: route.worktree,
                files: route.files,
                initialIndex: route.initialIndex
            ) {
                FileDiffView(viewModel: diffVM)
            }
        }
        .confirmationDialog(
            "高風險操作：確定要合併此 Worktree？",
            isPresented: Binding(
                get: { pendingMergeWorktree != nil },
                set: { if !$0 { pendingMergeWorktree = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let worktree = pendingMergeWorktree {
                Button("合併並保留 Worktree") {
                    pendingMergeWorktree = nil
                    Task { await viewModel.mergeWorktree(worktree, removeAfterMerge: false) }
                }
                Button("合併並刪除 Worktree", role: .destructive) {
                    pendingMergeWorktree = nil
                    Task { await viewModel.mergeWorktree(worktree, removeAfterMerge: true) }
                }
            }
            Button("取消", role: .cancel) {
                pendingMergeWorktree = nil
            }
        } message: {
            Text("此操作會將變更寫入目標分支 \(pendingMergeWorktree?.baseBranch ?? "")，建議先確認 Diff 摘要無誤。")
        }
        .confirmationDialog(
            "高風險操作：確定要刪除此 Worktree？",
            isPresented: Binding(
                get: { pendingRemoveWorktree != nil },
                set: { if !$0 { pendingRemoveWorktree = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let worktree = pendingRemoveWorktree {
                Button("確定刪除 \(worktree.branch)", role: .destructive) {
                    pendingRemoveWorktree = nil
                    Task { await viewModel.removeWorktree(worktree) }
                }
            }
            Button("取消", role: .cancel) {
                pendingRemoveWorktree = nil
            }
        } message: {
            Text("刪除 Worktree 屬於不可逆操作，尚未合併的變更將會遺失。")
        }
    }

    private var worktreePickerStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(viewModel.worktrees) { worktree in
                    let isSelected = worktree.worktreeId == viewModel.selectedWorktree?.worktreeId
                    Button {
                        viewModel.selectWorktree(worktreeId: worktree.worktreeId)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.triangle.branch")
                                .font(.caption2)
                            Text(worktree.branch)
                                .font(.caption.monospaced().weight(.semibold))
                        }
                        .foregroundStyle(isSelected ? palette.amber : palette.textSecondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(isSelected ? palette.amberSoft : palette.surface)
                        .overlay {
                            Capsule().stroke(
                                isSelected ? palette.amberBorder : palette.borderHairline,
                                lineWidth: 1
                            )
                        }
                        .clipShape(Capsule())
                    }
                }
            }
        }
    }

    private func worktreeSummaryCard(worktree: WorktreeDto, summary: ChangeSummaryDto?) -> some View {
        let totalFiles = Int(summary?.fileCount ?? 0)
        let viewedFiles = Int(summary?.viewedCount ?? 0)
        let progress: Double = totalFiles > 0 ? min(1, Double(viewedFiles) / Double(totalFiles)) : 0
        let pct = Int((progress * 100).rounded())

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(worktree.branch) → \(worktree.baseBranch)")
                        .font(.subheadline.monospaced().weight(.bold))
                        .foregroundStyle(palette.textPrimary)
                        .lineLimit(1)
                    Text("Owner: \(worktree.ownerName.isEmpty ? "—" : worktree.ownerName) · \(totalFiles) 個變更檔案")
                        .font(.caption2)
                        .foregroundStyle(palette.textSecondary)
                }
                Spacer()
                if let summary {
                    HStack(spacing: 6) {
                        Text("+\(summary.addedLines)")
                            .foregroundStyle(palette.emerald)
                        Text("-\(summary.removedLines)")
                            .foregroundStyle(palette.rose)
                    }
                    .font(.caption.monospaced().weight(.bold))
                }
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(palette.pillNeutral)
                    Capsule()
                        .fill(palette.emerald)
                        .frame(width: max(0, geo.size.width * progress))
                }
            }
            .frame(height: 6)

            HStack {
                Text("審閱進度：已閱 \(viewedFiles) / \(totalFiles)（\(pct)%）")
                    .font(.caption2)
                    .foregroundStyle(palette.textSecondary)
                Spacer()
                HStack(spacing: 10) {
                    ForEach(ReviewFilter.allCases, id: \.self) { option in
                        Button {
                            reviewFilter = option
                        } label: {
                            Text(option.rawValue)
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(reviewFilter == option ? palette.amber : palette.textMuted)
                        }
                    }
                }
            }
        }
        .padding(14)
        .background(palette.surface)
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .stroke(palette.borderHairline, lineWidth: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    @ViewBuilder
    private func changedFilesSection(worktree: WorktreeDto, summary: ChangeSummaryDto?) -> some View {
        if let summary {
            let displayedFiles = reviewFilter == .unviewed
                ? summary.files.filter { !$0.isViewed }
                : summary.files

            if displayedFiles.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(palette.emerald)
                        .font(.title3)
                    Text(reviewFilter == .unviewed ? "此 Worktree 的所有變更檔案皆已審閱完成！" : "目前沒有變更檔案")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.emerald)
                }
                .frame(maxWidth: .infinity)
                .padding(20)
                .background(palette.surface)
                .overlay {
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(palette.borderHairline, lineWidth: 1)
                }
                .clipShape(RoundedRectangle(cornerRadius: 16))
            } else {
                LazyVStack(spacing: 8) {
                    ForEach(Array(displayedFiles.enumerated()), id: \.element.id) { index, file in
                        fileRowCard(worktree: worktree, files: displayedFiles, index: index, file: file)
                    }
                }
            }
        } else if viewModel.isLoading {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small).tint(palette.amber)
                Text("載入變更摘要中...")
                    .font(.caption)
                    .foregroundStyle(palette.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(20)
        } else {
            VStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.title3)
                    .foregroundStyle(palette.rose)
                Text("無法載入變更摘要")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(palette.textPrimary)
                Text(viewModel.selectedSummaryError ?? "請檢查網路或 Daemon 狀態後再試。")
                    .font(.caption)
                    .foregroundStyle(palette.textSecondary)
                    .multilineTextAlignment(.center)
                Button {
                    Task { await viewModel.reload() }
                } label: {
                    Label("重新載入", systemImage: "arrow.clockwise")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.onAmber)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(palette.amber)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
            .frame(maxWidth: .infinity)
            .padding(20)
            .background(palette.surface)
            .overlay {
                RoundedRectangle(cornerRadius: 16)
                    .stroke(palette.roseBorder, lineWidth: 1)
            }
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
    }

    private func fileRowCard(
        worktree: WorktreeDto,
        files: [ChangedFileSummaryDto],
        index: Int,
        file: ChangedFileSummaryDto
    ) -> some View {
        let url = URL(fileURLWithPath: file.path)
        let fileName = url.lastPathComponent
        let dirPath = url.deletingLastPathComponent().path
        let displayDir = dirPath == "/" || dirPath == "." ? "" : dirPath
        let isToggling = viewModel.togglingPaths.contains(file.path)

        return HStack(spacing: 10) {
            NavigationLink(value: FileDiffRoute(worktree: worktree, files: files, initialIndex: index)) {
                HStack(spacing: 10) {
                    Text(kindBadge(file.kind))
                        .font(.caption2.monospaced().weight(.bold))
                        .foregroundStyle(kindColor(file.kind))
                        .frame(width: 24, height: 24)
                        .background(kindColor(file.kind).opacity(0.16))
                        .clipShape(RoundedRectangle(cornerRadius: 7))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(fileName)
                            .font(.subheadline.monospaced().weight(.semibold))
                            .foregroundStyle(palette.textPrimary)
                            .lineLimit(1)

                        if !displayDir.isEmpty {
                            Text(displayDir)
                                .font(.caption2.monospaced())
                                .foregroundStyle(palette.textMuted)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }

                        HStack(spacing: 6) {
                            if file.isBinary {
                                Text("BINARY")
                                    .foregroundStyle(palette.textSecondary)
                            } else {
                                Text("+\(file.addedLines)")
                                    .foregroundStyle(palette.emerald)
                                Text("-\(file.removedLines)")
                                    .foregroundStyle(palette.rose)
                            }
                            if file.changedSinceViewed {
                                Text("· 已更新")
                                    .foregroundStyle(palette.amber)
                            }
                        }
                        .font(.caption2.monospaced().weight(.semibold))
                    }
                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                Task { await viewModel.toggleViewed(worktree: worktree, file: file) }
            } label: {
                Group {
                    if isToggling {
                        ProgressView().controlSize(.mini).tint(palette.emerald)
                    } else {
                        Image(systemName: "checkmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(file.isViewed ? palette.onAmber : palette.textMuted)
                    }
                }
                .frame(width: 30, height: 30)
                .background(file.isViewed ? palette.emerald : palette.surfaceElevated)
                .overlay {
                    Circle().stroke(
                        file.isViewed ? palette.emerald : palette.borderStrong,
                        lineWidth: 1
                    )
                }
                .clipShape(Circle())
            }
            .disabled(isToggling)
            .accessibilityLabel(file.isViewed ? "取消已閱 \(fileName)" : "標記為已閱 \(fileName)")
        }
        .padding(12)
        .background(palette.surface)
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .stroke(palette.borderHairline, lineWidth: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func stickyActionFooter(worktree: WorktreeDto) -> some View {
        HStack(spacing: 10) {
            Button {
                pendingMergeWorktree = worktree
            } label: {
                Label("合併至 \(worktree.baseBranch)", systemImage: "arrow.triangle.merge")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(palette.onAmber)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(palette.amber)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .disabled(viewModel.isMutating)

            Button(role: .destructive) {
                pendingRemoveWorktree = worktree
            } label: {
                Label("移除", systemImage: "trash")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(palette.rose)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .background(palette.roseSoft)
                    .overlay {
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(palette.roseBorder, lineWidth: 1)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .disabled(viewModel.isMutating)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(palette.barBackground)
        .overlay(alignment: .top) {
            Rectangle().fill(palette.borderHairline).frame(height: 1)
        }
    }

    private func bannerCard(_ message: String, isError: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(isError ? palette.rose : palette.emerald)
            Text(message)
                .font(.caption)
                .foregroundStyle(palette.textPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(11)
        .background(isError ? palette.roseSoft : palette.emeraldSoft)
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .stroke(isError ? palette.roseBorder : palette.emeraldBorder, lineWidth: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func emptyCard(icon: String, title: String, subtitle: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 30))
                .foregroundStyle(palette.amber)
            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(palette.textPrimary)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(palette.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(24)
        .background(palette.surface)
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .stroke(palette.borderHairline, lineWidth: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func kindBadge(_ kind: ChangeKindVo) -> String {
        switch kind {
        case .added: return "A"
        case .modified: return "M"
        case .deleted: return "D"
        case .renamed: return "R"
        case .unknown: return "?"
        }
    }

    private func kindColor(_ kind: ChangeKindVo) -> Color {
        switch kind {
        case .added: return palette.emerald
        case .modified: return palette.cyan
        case .deleted: return palette.rose
        case .renamed: return palette.violet
        case .unknown: return palette.textSecondary
        }
    }
}
