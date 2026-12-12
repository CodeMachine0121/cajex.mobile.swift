import SwiftUI
import CajexDomain

/// Compact row showing the embedded Tailscale node state in Cajex dark theme.
struct TailscaleNodeStatusView: View {
    let status: TailscaleNodeStatusVo
    private let palette = CajexPalette()

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            ZStack {
                Circle()
                    .fill(tint.opacity(0.16))
                    .frame(width: 34, height: 34)
                Image(systemName: iconName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(tint)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(status.displayTitle)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.textPrimary)
                Text(status.detail)
                    .font(.caption.monospaced())
                    .foregroundStyle(palette.textSecondary)
                    .textSelection(.enabled)
                    .lineLimit(2)
            }
            Spacer(minLength: 4)
            CajexPillView(
                badgeLabel,
                foreground: tint,
                background: tint.opacity(0.16),
                border: tint.opacity(0.35),
                isMonospaced: true
            )
        }
    }

    private var iconName: String {
        switch status {
        case .stopped: return "pause.circle.fill"
        case .starting: return "hourglass"
        case .needsLogin: return "person.crop.circle.badge.exclamationmark"
        case .running: return "checkmark.shield.fill"
        case .failed: return "exclamationmark.triangle.fill"
        }
    }

    private var badgeLabel: String {
        switch status {
        case .stopped: return "Stopped"
        case .starting: return "Starting"
        case .needsLogin: return "Auth"
        case .running: return "Encrypted"
        case .failed: return "Fallback"
        }
    }

    private var tint: Color {
        switch status {
        case .stopped: return palette.textMuted
        case .starting: return palette.cyan
        case .needsLogin: return palette.amber
        case .running: return palette.emerald
        case .failed: return palette.rose
        }
    }
}
