import SwiftUI
import CajexDomain

/// One registered project as a list row: tap selects it; open/close and freeze/thaw live in the "•••" menu.
/// State is shown by compact marks (checkmark = active, snowflake = frozen, dimmed = closed).
struct ProjectRowView: View {
    let project: ProjectDto
    let isActive: Bool
    let isFrozen: Bool
    let isMutating: Bool
    let onSelect: () -> Void
    let onToggleOpen: () -> Void
    let onToggleFreeze: () -> Void

    private let palette = CajexPalette()

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onSelect) {
                HStack(spacing: 12) {
                    Image(systemName: isActive ? "checkmark" : "folder")
                        .font(.subheadline.weight(isActive ? .bold : .regular))
                        .foregroundStyle(isActive ? palette.amber : palette.textMuted)
                        .frame(width: 20)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(project.name)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(project.isOpen ? palette.textPrimary : palette.textSecondary)
                                .lineLimit(1)
                            if isFrozen {
                                Image(systemName: "snowflake")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(palette.violet)
                                    .accessibilityLabel("已凍結")
                            }
                        }
                        Text(project.isOpen ? (project.currentBranch.isEmpty ? project.rootPath : project.currentBranch) : "已關閉")
                            .font(.caption.monospaced())
                            .foregroundStyle(palette.textMuted)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }

                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Menu {
                Button(action: onToggleOpen) {
                    Label(project.isOpen ? "關閉專案" : "開啟專案", systemImage: project.isOpen ? "xmark.circle" : "play.circle")
                }
                .disabled(isMutating)

                Button(action: onToggleFreeze) {
                    Label(isFrozen ? "解除凍結" : "凍結", systemImage: isFrozen ? "sun.max" : "snowflake")
                }
                .disabled(isMutating)
            } label: {
                CajexOverflowLabel()
            }
            .accessibilityLabel("\(project.name) 更多動作")
        }
        .padding(.leading, 12)
        .padding(.vertical, 6)
        .frame(minHeight: 56)
    }
}
