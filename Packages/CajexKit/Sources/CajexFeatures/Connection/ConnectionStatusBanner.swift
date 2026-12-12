import SwiftUI
import CajexDomain

/// Compact banner displaying non-connected / reconnecting states in the workspace.
public struct ConnectionStatusBanner: View {
    public let status: ConnectionStatusVo
    public let onRetry: () -> Void
    private let palette = CajexPalette()

    public init(status: ConnectionStatusVo, onRetry: @escaping () -> Void) {
        self.status = status
        self.onRetry = onRetry
    }

    public var body: some View {
        HStack(spacing: 10) {
            CajexStatusDotView(color: indicatorColor, size: 8)

            VStack(alignment: .leading, spacing: 2) {
                Text(status.displayTitle)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(palette.textPrimary)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(palette.textSecondary)
                        .lineLimit(2)
                }
            }

            Spacer()

            if case .reconnecting = status {
                ProgressView()
                    .controlSize(.small)
                    .tint(palette.amber)
            } else {
                Button("重連", action: onRetry)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(palette.onAmber)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(palette.amber)
                    .clipShape(Capsule())
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(indicatorColor.opacity(0.14))
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(indicatorColor.opacity(0.32))
                .frame(height: 1)
        }
    }

    private var indicatorColor: Color {
        switch status {
        case .tailscaleUnavailable: return palette.rose
        case .unpaired: return palette.amber
        case .connectedAuthenticated: return palette.emerald
        case .reconnecting: return palette.cyan
        case .disconnected: return palette.amber
        }
    }

    private var subtitle: String? {
        switch status {
        case .tailscaleUnavailable(let reason):
            return reason
        case .unpaired(let endpoint, let notice):
            if let notice, !notice.isEmpty { return notice }
            return endpoint.isEmpty ? "請返回 Server Hub 配對主機" : "已連上 \(endpoint)，等待裝置配對"
        case .connectedAuthenticated(let endpoint, let deviceName, let version):
            return "\(deviceName) · \(endpoint) (v\(version))"
        case .reconnecting(_, let detail):
            return detail
        case .disconnected(let endpoint, _):
            return "已中斷 \(endpoint)，點選重連即可恢復工作區"
        }
    }
}
