import Foundation

struct RemoteStatusWire: Decodable {
    let enabled: Bool?
    let hostname: String?
    let magicDnsName: String?
    let tailscaleIps: [String]?
    let endpoint: String?
    let currentDevice: PairedDeviceWire?
}
