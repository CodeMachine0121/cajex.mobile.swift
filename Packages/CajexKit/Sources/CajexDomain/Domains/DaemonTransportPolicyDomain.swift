import Foundation

/// Decides whether a request to the Daemon may leave the phone through the system network instead of the
/// embedded Tailscale node.
///
/// Requests carry the bearer access token, the refresh token, the one-time pairing code and terminal I/O, so they
/// must never cross a network that is not the tailnet in cleartext. A `100.64.0.0/10` address is carrier-grade NAT
/// space outside the tailnet, so on a cellular or hotel network it can belong to a stranger. The system route is
/// therefore accepted only when the transport itself encrypts and authenticates the Daemon: an `https` endpoint,
/// whose certificate the system validates. Plain `http` is accepted only through the embedded node.
public struct DaemonTransportPolicyDomain: Equatable, Sendable {
    private let scheme: String

    public init(endpoint: DaemonEndpointVo) {
        self.scheme = endpoint.baseURL.scheme?.lowercased() ?? ""
    }

    /// Throws `DomainError.insecureTransportRefused` when the endpoint cannot be reached safely without the tailnet.
    public func authorizeSystemNetworkRoute() throws {
        guard scheme == "https" else {
            throw DomainError.insecureTransportRefused(
                "內嵌 Tailscale 節點尚未連上 tailnet。請先登入 Tailscale 網路並等待節點就緒；若 Daemon 提供 HTTPS 位址，也可改用 https:// 位址。"
            )
        }
    }
}
