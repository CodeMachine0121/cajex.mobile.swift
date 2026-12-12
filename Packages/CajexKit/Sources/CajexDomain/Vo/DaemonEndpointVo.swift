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

        let normalizedHost = parsedHost.lowercased()
        if normalizedHost == "login.tailscale.com" || normalizedHost.hasSuffix(".login.tailscale.com") {
            throw DomainError.invalidEndpoint(
                "這看起來是 Tailscale 登入網址（login.tailscale.com），請改填 Mac 上 Cajex TUI Remote 視窗顯示的 Daemon 位址（例：100.x.x.x:41643 或主機.ts.net）"
            )
        }

        self.baseURL = resolvedURL
        self.host = parsedHost
    }

    public func procedureURL(path: String) -> URL {
        let cleanPath = path.hasPrefix("/") ? String(path.dropFirst()) : path
        return baseURL.appendingPathComponent(cleanPath)
    }
}
