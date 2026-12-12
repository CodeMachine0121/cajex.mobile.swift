import Foundation
import CajexDomain

struct MockFeatureNetworkPathMonitor: INetworkPathMonitor, Sendable {
    func pathUpdates() -> AsyncStream<NetworkPathSnapshotVo> {
        AsyncStream { $0.finish() }
    }
}
