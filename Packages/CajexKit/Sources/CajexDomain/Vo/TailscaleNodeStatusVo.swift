import Foundation

/// Lifecycle of the embedded Tailscale node living inside the app process.
public enum TailscaleNodeStatusVo: Equatable, Sendable {
    case stopped
    case starting
    /// The node has no valid login yet; the user must open `authURL` once to sign into their tailnet.
    case needsLogin(authURL: URL)
    case running(tailscaleIPs: [String], hostname: String)
    case failed(String)

    public var isRunning: Bool {
        if case .running = self { return true }
        return false
    }

    public var isLoginRequired: Bool {
        if case .needsLogin = self { return true }
        return false
    }

    public var authURL: URL? {
        if case .needsLogin(let authURL) = self { return authURL }
        return nil
    }

    public var displayTitle: String {
        switch self {
        case .stopped: return "內嵌 Tailscale 已停止"
        case .starting: return "內嵌 Tailscale 啟動中"
        case .needsLogin: return "需要登入 Tailscale 網路"
        case .running: return "內嵌 Tailscale 已連上"
        case .failed: return "內嵌 Tailscale 無法啟動"
        }
    }

    public var detail: String {
        switch self {
        case .stopped:
            return "尚未啟動節點"
        case .starting:
            return "正在加入 tailnet…"
        case .needsLogin:
            return "點選「登入 Tailscale 網路」完成一次性登入，之後不需再安裝 Tailscale App。"
        case .running(let tailscaleIPs, let hostname):
            return ([hostname] + tailscaleIPs).filter { !$0.isEmpty }.joined(separator: " · ")
        case .failed(let reason):
            return reason
        }
    }
}
