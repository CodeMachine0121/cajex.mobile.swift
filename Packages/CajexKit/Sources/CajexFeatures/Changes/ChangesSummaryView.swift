import SwiftUI
import CajexDomain

/// Compact mobile-friendly Worktree & Change summary view (MVP §5).
/// High-risk Merge and Remove Worktree operations require explicit confirmation dialogs.
public struct ChangesSummaryView: View {
    private let viewModel: ChangesViewModel
    private let connectionViewModel: ConnectionViewModel

    @State private var pendingMergeWorktree: WorktreeDto?
    @State private var pendingRemoveWorktree: WorktreeDto?

    public init(viewModel: ChangesViewModel, connectionViewModel: ConnectionViewModel) {
        self.viewModel = viewModel
        self.connectionViewModel = connectionViewModel
    }

    public var body: some View {
        List {
            if let feedback = viewModel.feedbackMessage {
                Text(feedback)
                    .foregroundStyle(.green)
                    .font(.callout)
            }
            if let errorMessage = viewModel.errorMessage {
                Text(errorMessage)
                    .foregroundStyle(.red)
                    .font(.callout)
            }

            if viewModel.worktrees.isEmpty && !viewModel.isLoading {
                ContentUnavailableView(
                    "沒有活動中的 Worktree",
                    systemImage: "doc.text.magnifyingglass",
                    description: Text("目前沒有可檢視變更摘要的 Worktree。")
                )
            } else {
                ForEach(viewModel.worktrees) { worktree in
                    Section {
                        if let summary = viewModel.summariesByWorktreeId[worktree.worktreeId] {
                            HStack(spacing: 12) {
                                Label("\(summary.fileCount) 檔案", systemImage: "doc.on.doc")
                                Text("+\(summary.addedLines)")
                                    .foregroundStyle(.green)
                                    .font(.callout.monospaced())
                                Text("-\(summary.removedLines)")
                                    .foregroundStyle(.red)
                                    .font(.callout.monospaced())
                                Spacer()
                                Text("已閱 \(summary.viewedCount)/\(summary.fileCount)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            ForEach(summary.files.prefix(20)) { file in
                                HStack {
                                    Text(kindBadge(file.kind))
                                        .font(.caption2.monospaced().bold())
                                        .frame(width: 18)
                                        .foregroundStyle(kindColor(file.kind))
                                    Text(file.path)
                                        .font(.caption.monospaced())
                                        .lineLimit(1)
                                    Spacer()
                                    if file.isBinary {
                                        Text("BIN")
                                            .font(.caption2.monospaced())
                                            .foregroundStyle(.secondary)
                                    } else {
                                        Text("+\(file.addedLines) -\(file.removedLines)")
                                            .font(.caption2.monospaced())
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            if summary.files.count > 20 {
                                Text("其餘 \(summary.files.count - 20) 個檔案請於本機精細檢視。")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } else {
                            Text("載入變更摘要中...")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        HStack(spacing: 12) {
                            Button("合併至 \(worktree.baseBranch)") {
                                pendingMergeWorktree = worktree
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .disabled(viewModel.isMutating)

                            Button("刪除 Worktree", role: .destructive) {
                                pendingRemoveWorktree = worktree
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .disabled(viewModel.isMutating)
                        }
                    } header: {
                        Text("\(worktree.branch) (\(worktree.ownerName))")
                    }
                }
            }
        }
        .refreshable {
            await viewModel.reload()
        }
        .task(id: connectionViewModel.reconnectEpoch) {
            await viewModel.reload()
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
            Text("此操作會將變更寫入目標分支 \(pendingMergeWorktree?.baseBranch ?? "")，建議先確認變更摘要無誤。")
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
            Text("刪除 Worktree 屬於不可逆操作，若仍有未合併變更將會被拒絕或遺失。")
        }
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
        case .added: return .green
        case .modified: return .blue
        case .deleted: return .red
        case .renamed: return .purple
        case .unknown: return .secondary
        }
    }
}
