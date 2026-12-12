import Foundation

/// One stay of the app in the background, deciding what the return to the foreground has to repair.
///
/// iOS suspends an app a few seconds after it leaves the screen and may then reclaim its sockets (Apple TN2277), which
/// leaves the embedded Tailscale node with a dead loopback proxy and dead UDP sockets while it still reports running.
/// A stay shorter than `minimumSuspendedDuration` (a quick app switch, answering a notification) almost never reaches
/// that point, so the node and its live streams are kept; any longer stay rebuilds the node. The rare short stay that
/// did lose its sockets is still repaired by the one-time rebuild-and-retry on the first failing idempotent request.
public struct BackgroundResumeDomain: Equatable, Sendable {
    private let enteredBackgroundAt: Date
    private let minimumSuspendedDuration: TimeInterval

    /// - Parameter minimumSuspendedDuration: stays at least this long rebuild the node; negative values become 0.
    public init(enteredBackgroundAt: Date, minimumSuspendedDuration: TimeInterval = 10) {
        self.enteredBackgroundAt = enteredBackgroundAt
        self.minimumSuspendedDuration = max(0, minimumSuspendedDuration)
    }

    /// Whether the embedded node must be rebuilt before reconnecting, for a return to the foreground at `resumedAt`.
    public func requiresNodeRebuild(resumedAt: Date) -> Bool {
        resumedAt.timeIntervalSince(enteredBackgroundAt) >= minimumSuspendedDuration
    }
}
