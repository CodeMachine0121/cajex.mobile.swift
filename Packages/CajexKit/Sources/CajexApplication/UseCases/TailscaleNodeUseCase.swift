import Foundation
import CajexDomain

/// Exposes the embedded Tailscale node lifecycle to the Features layer, so users sign into their tailnet
/// directly inside Cajex Mobile and never need the separate Tailscale iOS app.
public struct TailscaleNodeUseCase: Sendable {
    private let tailscaleNodeProxy: any ITailscaleNodeProxy

    public init(tailscaleNodeProxy: any ITailscaleNodeProxy) {
        self.tailscaleNodeProxy = tailscaleNodeProxy
    }

    public func start() async -> TailscaleNodeStatusVo {
        await tailscaleNodeProxy.start()
    }

    public func currentStatus() async -> TailscaleNodeStatusVo {
        await tailscaleNodeProxy.currentStatus()
    }

    public func statusUpdates() -> AsyncStream<TailscaleNodeStatusVo> {
        tailscaleNodeProxy.statusUpdates()
    }

    public func stop() async {
        await tailscaleNodeProxy.stop()
    }
}
