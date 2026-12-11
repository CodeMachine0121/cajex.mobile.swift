import SwiftUI
import CajexDomain

/// One saved Mac / Cajex host connection: active marker, host endpoint and device name.
struct ConnectionRowView: View {
    let connection: SavedConnectionDto
    let status: ConnectionStatusVo

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: connection.isActive ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(connection.isActive ? Color.green : Color.secondary)
                .font(.title3)
            VStack(alignment: .leading, spacing: 3) {
                Text(connection.host)
                    .font(.body.weight(.semibold))
                Text(connection.endpoint)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                Text("裝置名稱：\(connection.deviceName)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if connection.isActive {
                    Text(activeCaption)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.green)
                }
            }
            Spacer()
        }
        .contentShape(Rectangle())
    }

    private var activeCaption: String {
        "使用中 · \(status.displayTitle)"
    }
}
