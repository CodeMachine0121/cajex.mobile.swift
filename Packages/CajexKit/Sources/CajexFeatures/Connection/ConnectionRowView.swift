import SwiftUI
import CajexDomain

/// One saved Daemon Server card inside the Server Hub list.
struct ConnectionRowView: View {
    let connection: SavedConnectionDto
    let status: ConnectionStatusVo
    let isBusy: Bool
    let onSwitchAndEnter: () -> Void
    let onSetActive: () -> Void
    let onRemove: () -> Void

    private let palette = CajexPalette()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                CajexStatusDotView(color: dotColor, size: 8)
                    .padding(.top, 5)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(connection.host)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(palette.textPrimary)
                            .lineLimit(1)
                        CajexPillView(
                            badgeTitle,
                            foreground: dotColor,
                            background: dotColor.opacity(0.16)
                        )
                    }

                    Text(connection.endpoint)
                        .font(.caption.monospaced())
                        .foregroundStyle(palette.cyan)
                        .lineLimit(1)

                    Text("已配對裝置：\(connection.deviceName)")
                        .font(.caption2)
                        .foregroundStyle(palette.textMuted)
                }

                Spacer(minLength: 4)
            }

            HStack(spacing: 8) {
                Button(action: onSwitchAndEnter) {
                    Label("切換並進入", systemImage: "bolt.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.amber)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(palette.amberSoft)
                        .overlay {
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(palette.amberBorder, lineWidth: 1)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .disabled(isBusy)

                Button(action: onSetActive) {
                    Text("設為主機")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.textPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(palette.surfaceElevated)
                        .overlay {
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(palette.borderHairline, lineWidth: 1)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .disabled(isBusy)

                Button(role: .destructive, action: onRemove) {
                    Image(systemName: "trash")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.rose)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(palette.roseSoft)
                        .overlay {
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(palette.roseBorder, lineWidth: 1)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .disabled(isBusy)
                .accessibilityLabel("移除主機 \(connection.host)")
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

    private var dotColor: Color {
        if connection.isActive {
            return status.isAuthenticated ? palette.emerald : palette.amber
        }
        return palette.cyan
    }

    private var badgeTitle: String {
        if connection.isActive {
            return status.isAuthenticated ? "已連線" : status.displayTitle
        }
        return "已配對待命"
    }
}
