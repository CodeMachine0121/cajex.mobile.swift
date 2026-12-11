import SwiftUI
import CajexDomain

/// Compact row showing the embedded Tailscale node state.
struct TailscaleNodeStatusView: View {
    let status: TailscaleNodeStatusVo

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: iconName)
                .foregroundStyle(tint)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(status.displayTitle)
                    .font(.subheadline.weight(.semibold))
                Text(status.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        }
    }

    private var iconName: String {
        switch status {
        case .stopped: return "pause.circle"
        case .starting: return "hourglass"
        case .needsLogin: return "person.crop.circle.badge.exclamationmark"
        case .running: return "checkmark.shield.fill"
        case .failed: return "exclamationmark.triangle.fill"
        }
    }

    private var tint: Color {
        switch status {
        case .stopped: return .gray
        case .starting: return .yellow
        case .needsLogin: return .orange
        case .running: return .green
        case .failed: return .red
        }
    }
}
