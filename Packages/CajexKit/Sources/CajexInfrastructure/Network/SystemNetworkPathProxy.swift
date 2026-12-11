import Foundation
import Network
import CajexDomain

/// Observes iOS/macOS network path switches (Wi-Fi <-> 4G/5G, offline -> online) via `NWPathMonitor`.
public final class SystemNetworkPathProxy: INetworkPathProxy, Sendable {
    public init() {}

    public func pathUpdates() -> AsyncStream<NetworkPathSnapshotVo> {
        AsyncStream { continuation in
            let monitor = NWPathMonitor()
            let queue = DispatchQueue(label: "dev.cajex.mobile.network-path-monitor")
            let counter = LockedGenerationCounter()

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
                let generation = counter.next()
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

private final class LockedGenerationCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0

    func next() -> Int {
        lock.lock()
        defer { lock.unlock() }
        value += 1
        return value
    }
}

/// System wall clock implementing `IClockProxy`.
public struct SystemClockProxy: IClockProxy, Sendable {
    public init() {}

    public func now() -> Date {
        Date()
    }
}
