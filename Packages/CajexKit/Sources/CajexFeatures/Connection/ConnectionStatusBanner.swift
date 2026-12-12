import SwiftUI
import CajexDomain

/// One-line banner for non-connected / reconnecting states in the workspace.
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
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.textPrimary)
                if case .tailscaleUnavailable(let reason) = status {
                    Text(reason)
                        .font(.caption)
                        .foregroundStyle(palette.textSecondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            if case .reconnecting = status {
                ProgressView()
                    .controlSize(.small)
                    .tint(palette.cyan)
            } else {
                Button("重連", action: onRetry)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(palette.onAmber)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 32)
                    .background(palette.amber)
                    .clipShape(Capsule())
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(indicatorColor.opacity(0.14))
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(indicatorColor.opacity(0.32))
                .frame(height: 1)
        }
    }

    private var title: String {
        switch status {
        case .tailscaleUnavailable: return "無法連線"
        case .unpaired: return "未配對"
        case .connectedAuthenticated: return "已連線"
        case .reconnecting: return "重新連線中…"
        case .disconnected: return "已中斷連線"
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
}
