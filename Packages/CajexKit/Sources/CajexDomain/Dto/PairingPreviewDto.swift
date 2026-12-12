import Foundation

/// The Daemon a scanned pairing QR code points at, shown to the user for confirmation before anything is sent to it.
public struct PairingPreviewDto: Equatable, Sendable {
    /// The host exactly as it will be contacted (Tailscale IP or MagicDNS name).
    public let host: String
    /// The full normalized Daemon URL, including scheme and port.
    public let endpoint: String

    public init(host: String, endpoint: String) {
        self.host = host
        self.endpoint = endpoint
    }
}
