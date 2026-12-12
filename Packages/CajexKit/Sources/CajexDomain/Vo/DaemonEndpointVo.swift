import Foundation

/// Normalized Tailscale Daemon endpoint value object (accepts Tailscale IP, MagicDNS hostname, or full URL).
/// The host must be on the tailnet (see `TailnetHostVo`): every Daemon call takes this value, so an endpoint from a
/// scanned QR code, manual entry, or a saved connection can never reach a machine outside the tailnet.
public struct DaemonEndpointVo: Equatable, Hashable, Sendable {
    public let baseURL: URL
    public let host: String

    public init(rawInput: String, defaultPort: Int = 41643) throws {
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw DomainError.invalidEndpoint("請輸入 Daemon 的 Tailscale IP 或 MagicDNS 名稱")
        }

        let normalizedString: String
        let loweredInput = trimmed.lowercased()
        if loweredInput.hasPrefix("http://") || loweredInput.hasPrefix("https://") {
            normalizedString = trimmed.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        } else if trimmed.hasPrefix("[") && trimmed.hasSuffix("]") {
            normalizedString = "http://\(trimmed):\(defaultPort)"
        } else if !trimmed.hasPrefix("["), trimmed.filter({ $0 == ":" }).count >= 2 {
            // A bare IPv6 address (no brackets, so no port either).
            normalizedString = "http://[\(trimmed)]:\(defaultPort)"
        } else if trimmed.contains(":") {
            normalizedString = "http://\(trimmed)"
        } else {
            normalizedString = "http://\(trimmed):\(defaultPort)"
        }

        guard var components = URLComponents(string: normalizedString),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let parsedHost = components.host,
              !parsedHost.isEmpty
        else {
            throw DomainError.invalidEndpoint(trimmed)
        }
        components.scheme = scheme
        guard let resolvedURL = components.url else {
            throw DomainError.invalidEndpoint(trimmed)
        }

        let normalizedHost = parsedHost.lowercased()
        if normalizedHost == "login.tailscale.com" || normalizedHost.hasSuffix(".login.tailscale.com") {
            throw DomainError.invalidEndpoint(
                "這看起來是 Tailscale 登入網址（login.tailscale.com），請改填 Mac 上 Cajex TUI Remote 視窗顯示的 Daemon 位址（例：100.x.x.x:41643 或主機.ts.net）"
            )
        }

        if components.user != nil || components.password != nil {
            throw DomainError.invalidEndpoint(
                "位址不可包含「@」前的帳號資訊（這常被用來偽裝真正的主機），請改填 Mac 上 Cajex TUI Remote 視窗顯示的 100.x.x.x 位址或 *.ts.net 名稱"
            )
        }
        if let port = components.port, !(1...65535).contains(port) {
            throw DomainError.invalidEndpoint("埠號 \(port) 超出範圍（1–65535）")
        }
        _ = try TailnetHostVo(urlHost: parsedHost)

        self.baseURL = resolvedURL
        self.host = parsedHost
    }

    public func procedureURL(path: String) -> URL {
        let cleanPath = path.hasPrefix("/") ? String(path.dropFirst()) : path
        return baseURL.appendingPathComponent(cleanPath)
    }
}
