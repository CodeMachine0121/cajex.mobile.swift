import Foundation

/// Normalized Tailscale Daemon endpoint value object (accepts Tailscale IP, MagicDNS hostname, or full URL).
public struct DaemonEndpointVo: Equatable, Hashable, Sendable {
    public let baseURL: URL
    public let host: String

    public init(rawInput: String, defaultPort: Int = 41643) throws {
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw DomainError.invalidEndpoint("請輸入 Daemon 的 Tailscale IP 或 MagicDNS 名稱")
        }

        let normalizedString: String
        if trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") {
            normalizedString = trimmed.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        } else if trimmed.contains(":") {
            normalizedString = "http://\(trimmed)"
        } else {
            normalizedString = "http://\(trimmed):\(defaultPort)"
        }

        guard let components = URLComponents(string: normalizedString),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let parsedHost = components.host,
              !parsedHost.isEmpty,
              let resolvedURL = components.url
        else {
            throw DomainError.invalidEndpoint(trimmed)
        }

        self.baseURL = resolvedURL
        self.host = parsedHost
    }

    public func procedureURL(path: String) -> URL {
        let cleanPath = path.hasPrefix("/") ? String(path.dropFirst()) : path
        return baseURL.appendingPathComponent(cleanPath)
    }
}

/// The four explicit connection states required by the Cajex Remote MVP Specification (§4.1).
public enum ConnectionStatusVo: Equatable, Sendable {
    /// Tailscale network is unavailable or the Daemon node is unreachable.
    case tailscaleUnavailable(reason: String)
    /// Daemon is reachable over Tailscale, but this iPhone is not yet paired (or its credential was revoked).
    case unpaired(endpoint: String, notice: String?)
    /// Paired and authenticated with a valid Device Token.
    case connectedAuthenticated(endpoint: String, deviceName: String, daemonVersion: String)
    /// App resumed from background or mobile network switched (4G/5G/Wi-Fi); re-establishing streams & snapshot.
    case reconnecting(endpoint: String, detail: String)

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
        }
    }

    public var isAuthenticated: Bool {
        if case .connectedAuthenticated = self { return true }
        return false
    }
}
