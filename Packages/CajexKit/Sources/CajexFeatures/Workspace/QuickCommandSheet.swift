import SwiftUI
import CajexDomain

/// Mobile equivalent of Desktop `⌘K` Command Palette — every entry calls a real remote-allowed action.
struct QuickCommandSheet: View {
    enum CommandAction: String, Identifiable {
        case startAgent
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
        let hint: String
        let isDestructive: Bool

        var id: String { action.id }
    }

    let activeServerName: String
    let activeProjectName: String?
    let isCurrentProjectFrozen: Bool
    let onSelect: (CommandAction) -> Void
    let onDismiss: () -> Void

    private let palette = CajexPalette()
    @State private var query = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    TextField("搜尋 Cajex 指令...", text: $query)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                        .autocorrectionDisabled()
                        .font(.subheadline)
                        .foregroundStyle(palette.textPrimary)
                        .padding(12)
                        .background(palette.inputBackground)
                        .overlay {
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(palette.borderHairline, lineWidth: 1)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 12))

                    ForEach(filteredCommands) { command in
                        Button {
                            onSelect(command.action)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: command.icon)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(command.isDestructive ? palette.rose : palette.amber)
                                    .frame(width: 24)
                                Text(command.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(command.isDestructive ? palette.rose : palette.textPrimary)
                                    .multilineTextAlignment(.leading)
                                Spacer()
                                CajexPillView(
                                    command.hint,
                                    foreground: command.isDestructive ? palette.rose : palette.textSecondary,
                                    background: command.isDestructive ? palette.roseSoft : palette.pillNeutral,
                                    isMonospaced: true
                                )
                            }
                            .padding(12)
                            .background(palette.surface)
                            .overlay {
                                RoundedRectangle(cornerRadius: 13)
                                    .stroke(
                                        command.isDestructive ? palette.roseBorder : palette.borderHairline,
                                        lineWidth: 1
                                    )
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 13))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
            }
            .background(palette.canvas.ignoresSafeArea())
            .navigationTitle("快速指令面板 (⌘K)")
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

    private var commands: [CommandItem] {
        var list: [CommandItem] = []
        if let projectName = activeProjectName {
            list.append(CommandItem(action: .startAgent, icon: "play.fill", title: "啟動新 Agent", hint: projectName, isDestructive: false))
            list.append(CommandItem(
                action: .toggleFreezeCurrent,
                icon: isCurrentProjectFrozen ? "sun.max.fill" : "snowflake",
                title: isCurrentProjectFrozen ? "解除凍結目前專案 (Thaw)" : "凍結目前專案 (Freeze)",
                hint: projectName,
                isDestructive: false
            ))
        }
        list.append(CommandItem(action: .switchProject, icon: "folder.fill", title: "切換或開關專案", hint: activeProjectName ?? "Projects", isDestructive: false))
        list.append(CommandItem(action: .freezeAll, icon: "snowflake", title: "凍結全部專案 (Freeze All)", hint: "All", isDestructive: false))
        list.append(CommandItem(action: .thawAll, icon: "sun.max.fill", title: "解除全部專案凍結 (Thaw All)", hint: "All", isDestructive: false))
        list.append(CommandItem(action: .goReview, icon: "doc.text.magnifyingglass", title: "前往 Review 檢視變更與 Diff", hint: "Review", isDestructive: false))
        list.append(CommandItem(action: .refreshAll, icon: "arrow.clockwise", title: "重新同步目前工作區資料", hint: "Sync", isDestructive: false))
        list.append(CommandItem(action: .switchServer, icon: "arrow.left.arrow.right", title: "切換 Daemon Server", hint: activeServerName, isDestructive: false))
        list.append(CommandItem(action: .returnToHub, icon: "house.fill", title: "返回 Server Hub 首頁", hint: "Tier 1", isDestructive: false))
        list.append(CommandItem(action: .disconnect, icon: "pause.circle.fill", title: "中斷目前主機連線", hint: "Disconnect", isDestructive: false))
        list.append(CommandItem(action: .stopDaemon, icon: "power", title: "停止遠端 Cajex Daemon（雙重確認）", hint: "Danger", isDestructive: true))
        return list
    }

    private var filteredCommands: [CommandItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return commands }
        return commands.filter {
            $0.title.localizedCaseInsensitiveContains(trimmed)
                || $0.hint.localizedCaseInsensitiveContains(trimmed)
        }
    }
}
