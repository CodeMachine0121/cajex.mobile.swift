import Foundation

public struct RemoteStatusDto: Equatable, Sendable {
    public let enabled: Bool
    public let hostname: String
    public let magicDnsName: String
    public let tailscaleIps: [String]
    public let endpoint: String
    public let currentDevice: PairedDeviceDto?

    public init(
        enabled: Bool,
        hostname: String,
        magicDnsName: String,
        tailscaleIps: [String],
        endpoint: String,
        currentDevice: PairedDeviceDto?
    ) {
        self.enabled = enabled
        self.hostname = hostname
        self.magicDnsName = magicDnsName
        self.tailscaleIps = tailscaleIps
        self.endpoint = endpoint
        self.currentDevice = currentDevice
    }
}
