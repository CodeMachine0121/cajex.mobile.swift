import Foundation

/// Embedded userspace Tailscale node capability: the iPhone joins the tailnet by itself,
/// so the separate Tailscale iOS app is never required.
public protocol ITailscaleNodeProxy: Sendable {
    /// Starts (or resumes) the embedded node. Idempotent: calling it while the node is running is a no-op.
    /// Returns immediately with the status observed right after launching; use `statusUpdates()` to follow progress.
    func start() async -> TailscaleNodeStatusVo
    func currentStatus() async -> TailscaleNodeStatusVo
    /// Emits the current status first, then every change (needs login, running, failed ...).
    func statusUpdates() -> AsyncStream<TailscaleNodeStatusVo>
    func stop() async
}
