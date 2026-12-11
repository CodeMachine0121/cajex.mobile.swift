import Foundation
import CajexDomain

/// Subset of Tailscale's `ipnstate.Status` JSON (as served by `tailscale_status_json`).
struct TailscaleStatusWire: Decodable {
    struct SelfNodeWire: Decodable {
        let hostName: String?

        enum CodingKeys: String, CodingKey {
            case hostName = "HostName"
        }
    }

    let backendState: String?
    let authURL: String?
    let tailscaleIPs: [String]?
    let selfNode: SelfNodeWire?

    enum CodingKeys: String, CodingKey {
        case backendState = "BackendState"
        case authURL = "AuthURL"
        case tailscaleIPs = "TailscaleIPs"
        case selfNode = "Self"
    }

    func toVo() -> TailscaleNodeStatusVo {
        switch backendState {
        case "Running":
            return .running(tailscaleIPs: tailscaleIPs ?? [], hostname: selfNode?.hostName ?? "")
        case "NeedsLogin":
            if let authURL, !authURL.isEmpty, let url = URL(string: authURL) {
                return .needsLogin(authURL: url)
            }
            return .starting
        case "NeedsMachineAuth":
            return .failed("此裝置需要 tailnet 管理員核准後才能加入。")
        case "Stopped":
            return .stopped
        default:
            return .starting
        }
    }
}
