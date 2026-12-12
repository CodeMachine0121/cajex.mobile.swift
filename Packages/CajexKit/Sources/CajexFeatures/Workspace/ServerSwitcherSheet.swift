import SwiftUI
import CajexDomain

/// Quick server switcher opened from the workspace header: checkmark marks the active server,
/// then "add" and "manage" rows at the end of the list.
struct ServerSwitcherSheet: View {
    let connectionViewModel: ConnectionViewModel
    let onSelectServer: (String) -> Void
    let onReturnToHub: () -> Void
    let onAddNewServer: () -> Void
    let onDismiss: () -> Void

    private let palette = CajexPalette()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    CajexListGroup {
                        ForEach(Array(connectionViewModel.connections.enumerated()), id: \.element.id) { index, connection in
                            if index > 0 {
                                CajexRowDivider()
                            }
                            serverRow(connection)
                        }
                    }

                    CajexListGroup {
                        actionRow("新增主機", systemImage: "plus", color: palette.amber, action: onAddNewServer)
                        CajexRowDivider()
                        actionRow("管理主機", systemImage: "list.bullet", color: palette.textPrimary, action: onReturnToHub)
                    }
                }
                .padding(16)
            }
            .background(palette.canvas.ignoresSafeArea())
            .navigationTitle("切換主機")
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

    private func serverRow(_ connection: SavedConnectionDto) -> some View {
        let dotColor = connection.isActive
            ? (connectionViewModel.status.isAuthenticated ? palette.emerald : palette.amber)
            : palette.textMuted

        return Button {
            onSelectServer(connection.connectionId)
        } label: {
            HStack(spacing: 12) {
                CajexStatusDotView(color: dotColor, size: 8)
                    .frame(width: 12)
                VStack(alignment: .leading, spacing: 3) {
                    Text(connection.host)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(palette.textPrimary)
                        .lineLimit(1)
                    Text(connection.endpoint)
                        .font(.caption.monospaced())
                        .foregroundStyle(palette.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer()
                if connection.isActive {
                    Image(systemName: "checkmark")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(palette.amber)
                        .accessibilityLabel("使用中")
                }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func actionRow(_ title: String, systemImage: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(color)
                    .frame(width: 12)
                Text(title)
                    .font(.body)
                    .foregroundStyle(color)
                Spacer()
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
