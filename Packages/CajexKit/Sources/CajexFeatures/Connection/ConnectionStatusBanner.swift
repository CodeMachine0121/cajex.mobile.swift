import SwiftUI
import CajexDomain

/// Persistent banner displaying the exact four connection states from Cajex Remote MVP Spec §4.1.
public struct ConnectionStatusBanner: View {
    public let status: ConnectionStatusVo
    public let onRetry: () -> Void

    public init(status: ConnectionStatusVo, onRetry: @escaping () -> Void) {
        self.status = status
        self.onRetry = onRetry
    }

    public var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(indicatorColor)
                .frame(width: 10, height: 10)

            VStack(alignment: .leading, spacing: 2) {
                Text(status.displayTitle)
                    .font(.subheadline.weight(.semibold))
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }

            Spacer()

            if case .reconnecting = status {
                ProgressView()
                    .controlSize(.small)
            } else {
                Button("重試", action: onRetry)
                    .font(.caption.weight(.medium))
                    .buttonStyle(.bordered)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(backgroundTint)
    }

    private var indicatorColor: Color {
        switch status {
        case .tailscaleUnavailable: return .red
        case .unpaired: return .orange
        case .connectedAuthenticated: return .green
        case .reconnecting: return .yellow
        }
    }

    private var backgroundTint: Color {
        indicatorColor.opacity(0.12)
    }

    private var subtitle: String? {
        switch status {
        case .tailscaleUnavailable(let reason):
            return reason
        case .unpaired(let endpoint, let notice):
            if let notice, !notice.isEmpty { return notice }
            return endpoint.isEmpty ? "請輸入 Daemon 位址與一次性配對碼" : "已連上 \(endpoint)，等待裝置配對"
        case .connectedAuthenticated(let endpoint, let deviceName, let version):
            return "\(deviceName) · \(endpoint) (v\(version))"
        case .reconnecting(_, let detail):
            return detail
        }
    }
}
