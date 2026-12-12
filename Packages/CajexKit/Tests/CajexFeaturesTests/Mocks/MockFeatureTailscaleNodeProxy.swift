import Foundation
import CajexDomain

struct MockFeatureTailscaleNodeProxy: ITailscaleNodeProxy, Sendable {
    let status: TailscaleNodeStatusVo

    init(status: TailscaleNodeStatusVo = .running(tailscaleIPs: ["100.100.0.1"], hostname: "cajex-ios")) {
        self.status = status
    }

    func start() async -> TailscaleNodeStatusVo { status }
    func currentStatus() async -> TailscaleNodeStatusVo { status }
    func statusUpdates() -> AsyncStream<TailscaleNodeStatusVo> {
        let current = status
        return AsyncStream { continuation in
            continuation.yield(current)
            continuation.finish()
        }
    }
    func stop() async {}
    func rebuild() async -> TailscaleNodeStatusVo { status }
}
