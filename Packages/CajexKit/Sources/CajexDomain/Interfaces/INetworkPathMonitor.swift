import Foundation

/// Monitors mobile network path transitions so streams and snapshots recover cleanly across 4G/5G/Wi-Fi changes.
public protocol INetworkPathMonitor: Sendable {
    func pathUpdates() -> AsyncStream<NetworkPathSnapshotVo>
}
