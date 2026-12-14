import SwiftUI
import CajexDomain

/// Mobile equivalent of Desktop `⌘K` Command Palette — every entry calls a real remote-allowed action.
struct QuickCommandSheet: View {
    enum CommandAction: String, Identifiable {
        case startAgent
        case openBoard
        case closeBoard
        case switchProject
        case toggleFreezeCurrent
        case freezeAll
        case thawAll
        case goReview
        case switchServer
        case returnToHub
        case refreshAll
        case disconnect
        case stopDaemon

        var id: String { rawValue }
    }

    struct CommandItem: Identifiable {
        let action: CommandAction
        let icon: String
        let title: String
        let isDestructive: Bool

        var id: String { action.id }
    }

    let activeProjectName: String?
    let canStartAgent: Bool
    let canCloseBoard: Bool
    let isCurrentProjectFrozen: Bool
    let onSelect: (CommandAction) -> Void
    let onDismiss: () -> Void

    private let palette = CajexPalette()
    @State private var query = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(palette.textMuted)
                        TextField("搜尋指令", text: $query)
                            #if os(iOS)
                            .textInputAutocapitalization(.never)
                            #endif
                            .autocorrectionDisabled()
                            .foregroundStyle(palette.textPrimary)
                    }
                    .font(.body)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(palette.inputBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                    CajexListGroup {
                        ForEach(Array(filteredCommands.filter { !$0.isDestructive }.enumerated()), id: \.element.id) { index, command in
                            if index > 0 {
                                CajexRowDivider()
                            }
                            commandRow(command)
                        }
                    }

                    let destructive = filteredCommands.filter(\.isDestructive)
                    if !destructive.isEmpty {
                        CajexListGroup {
                            ForEach(destructive) { command in
                                commandRow(command)
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(palette.canvas.ignoresSafeArea())
            .navigationTitle("指令")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(palette.barBackground, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成", action: onDismiss)
                        .foregroundStyle(palette.amber)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func commandRow(_ command: CommandItem) -> some View {
        Button {
            onSelect(command.action)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: command.icon)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(command.isDestructive ? palette.rose : palette.amber)
                    .frame(width: 12)
                Text(command.title)
                    .font(.body)
                    .foregroundStyle(command.isDestructive ? palette.rose : palette.textPrimary)
                Spacer()
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var commands: [CommandItem] {
        var list: [CommandItem] = []
        if activeProjectName != nil {
            if canStartAgent {
                list.append(CommandItem(action: .startAgent, icon: "play.fill", title: "啟動 Agent", isDestructive: false))
            }
            list.append(CommandItem(action: .openBoard, icon: "rectangle.stack.badge.plus", title: "開啟 Board", isDestructive: false))
            if canCloseBoard {
                list.append(CommandItem(action: .closeBoard, icon: "xmark.rectangle", title: "關閉 Board", isDestructive: true))
            }
            list.append(CommandItem(
                action: .toggleFreezeCurrent,
                icon: isCurrentProjectFrozen ? "sun.max.fill" : "snowflake",
                title: isCurrentProjectFrozen ? "解除凍結專案" : "凍結專案",
                isDestructive: false
            ))
        }
        list.append(CommandItem(action: .switchProject, icon: "folder", title: "切換專案", isDestructive: false))
        list.append(CommandItem(action: .goReview, icon: "doc.text.magnifyingglass", title: "前往 Review", isDestructive: false))
        list.append(CommandItem(action: .refreshAll, icon: "arrow.clockwise", title: "重新同步", isDestructive: false))
        list.append(CommandItem(action: .freezeAll, icon: "snowflake", title: "全部凍結", isDestructive: false))
        list.append(CommandItem(action: .thawAll, icon: "sun.max", title: "全部解除凍結", isDestructive: false))
        list.append(CommandItem(action: .switchServer, icon: "arrow.left.arrow.right", title: "切換主機", isDestructive: false))
        list.append(CommandItem(action: .returnToHub, icon: "house", title: "回到主機列表", isDestructive: false))
        list.append(CommandItem(action: .disconnect, icon: "pause.circle", title: "中斷連線", isDestructive: false))
        list.append(CommandItem(action: .stopDaemon, icon: "power", title: "停止 Daemon", isDestructive: true))
        return list
    }

    private var filteredCommands: [CommandItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return commands }
        return commands.filter { $0.title.localizedCaseInsensitiveContains(trimmed) }
    }
}
