import Foundation

/// Explicit connection states of the active Daemon Server session.
public enum ConnectionStatusVo: Equatable, Sendable {
    /// Tailscale network is unavailable or the Daemon node is unreachable.
    case tailscaleUnavailable(reason: String)
    /// Daemon is reachable over Tailscale, but this iPhone is not yet paired (or its credential was revoked).
    case unpaired(endpoint: String, notice: String?)
    /// Paired and authenticated with a valid Device Token.
    case connectedAuthenticated(endpoint: String, deviceName: String, daemonVersion: String)
    /// App resumed from background or mobile network switched (4G/5G/Wi-Fi); re-establishing streams & snapshot.
    case reconnecting(endpoint: String, detail: String)
    /// Explicitly disconnected by the user; server remains saved in Keychain and can be reconnected anytime.
    case disconnected(endpoint: String, host: String)

    public var displayTitle: String {
        switch self {
        case .tailscaleUnavailable:
            return "Tailscale 網路未就緒／無法連上 Daemon"
        case .unpaired:
            return "未配對"
        case .connectedAuthenticated:
            return "已連線並驗證成功"
        case .reconnecting:
            return "背景／網路中斷重連中"
        case .disconnected:
            return "已手動中斷連線"
        }
    }

    public var isAuthenticated: Bool {
        if case .connectedAuthenticated = self { return true }
        return false
    }

    public var isDisconnected: Bool {
        if case .disconnected = self { return true }
        return false
    }
}
