import SwiftUI
import CajexDomain

/// One saved Daemon Server row inside the Server Hub list.
/// Tapping the row is the row's main action; every other action lives in the trailing "•••" menu.
struct ConnectionRowView<MenuContent: View>: View {
    let connection: SavedConnectionDto
    let status: ConnectionStatusVo
    let isBusy: Bool
    let onTap: () -> Void
    @ViewBuilder let menuContent: () -> MenuContent

    private let palette = CajexPalette()

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onTap) {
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

                    Spacer(minLength: 4)

                    if let statusLabel {
                        Text(statusLabel)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(dotColor)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isBusy)

            Menu {
                menuContent()
            } label: {
                CajexOverflowLabel()
            }
            .accessibilityLabel("\(connection.host) 更多動作")
        }
        .padding(.leading, 12)
        .padding(.vertical, 6)
        .frame(minHeight: 60)
    }

    private var dotColor: Color {
        guard connection.isActive else { return palette.textMuted }
        switch status {
        case .connectedAuthenticated: return palette.emerald
        case .reconnecting: return palette.cyan
        case .disconnected, .unpaired: return palette.amber
        case .tailscaleUnavailable: return palette.rose
        }
    }

    /// Only non-healthy states get a word; a healthy connection is the green dot alone.
    private var statusLabel: String? {
        guard connection.isActive else { return nil }
        switch status {
        case .connectedAuthenticated: return nil
        case .reconnecting: return "重連中"
        case .disconnected: return "已中斷"
        case .unpaired: return "未配對"
        case .tailscaleUnavailable: return "無法連線"
        }
    }
}
