import Foundation
import os
import CajexDomain

/// 極簡 Mock：回放預設的節點狀態並記錄呼叫次數。
final class MockTailscaleNodeProxy: ITailscaleNodeProxy, Sendable {
    private struct State {
        var status: TailscaleNodeStatusVo
        var startCallCount = 0
        var stopCallCount = 0
    }

    private let state: OSAllocatedUnfairLock<State>

    init(status: TailscaleNodeStatusVo = .running(tailscaleIPs: ["100.100.0.1"], hostname: "cajex-ios")) {
        self.state = OSAllocatedUnfairLock(initialState: State(status: status))
    }

    var startCallCount: Int { state.withLock { $0.startCallCount } }
    var stopCallCount: Int { state.withLock { $0.stopCallCount } }

    func start() async -> TailscaleNodeStatusVo {
        state.withLock {
            $0.startCallCount += 1
            return $0.status
        }
    }

    func currentStatus() async -> TailscaleNodeStatusVo {
        state.withLock { $0.status }
    }

    func statusUpdates() -> AsyncStream<TailscaleNodeStatusVo> {
        let current = state.withLock { $0.status }
        return AsyncStream { continuation in
            continuation.yield(current)
            continuation.finish()
        }
    }

    func stop() async {
        state.withLock { $0.stopCallCount += 1 }
    }
}
