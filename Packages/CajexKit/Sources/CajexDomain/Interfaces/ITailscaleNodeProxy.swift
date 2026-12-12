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
    /// Tears the running node down and launches a fresh one from the persisted state directory (no new login).
    /// Needed after iOS suspended the app: the node's loopback proxy listener and UDP sockets may have been reclaimed
    /// while its status still reports running. Concurrent calls share one rebuild; returns the settled status.
    func rebuild() async -> TailscaleNodeStatusVo
}
