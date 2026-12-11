import Foundation
import Network
import os
import CajexDomain

/// Observes iOS/macOS network path switches (Wi-Fi <-> 4G/5G, offline -> online) via `NWPathMonitor`.
public final class NetworkPathMonitor: INetworkPathMonitor, Sendable {
    public init() {}

    public func pathUpdates() -> AsyncStream<NetworkPathSnapshotVo> {
        AsyncStream { continuation in
            let monitor = NWPathMonitor()
            let queue = DispatchQueue(label: "dev.cajex.mobile.network-path-monitor")
            let generationCounter = OSAllocatedUnfairLock(initialState: 0)

            monitor.pathUpdateHandler = { path in
                let interface: String
                if path.usesInterfaceType(.wifi) {
                    interface = "Wi-Fi"
                } else if path.usesInterfaceType(.cellular) {
                    interface = "4G/5G 行動網路"
                } else if path.usesInterfaceType(.wiredEthernet) {
                    interface = "有線網路"
                } else {
                    interface = "其他網路"
                }
                let generation = generationCounter.withLock { value -> Int in
                    value += 1
                    return value
                }
                continuation.yield(
                    NetworkPathSnapshotVo(
                        isSatisfied: path.status == .satisfied,
                        interfaceSummary: interface,
                        generation: generation
                    )
                )
            }

            continuation.onTermination = { _ in
                monitor.cancel()
            }
            monitor.start(queue: queue)
        }
    }
}
