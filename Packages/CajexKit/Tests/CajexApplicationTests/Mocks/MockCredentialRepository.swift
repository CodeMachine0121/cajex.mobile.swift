import Foundation
import os
import CajexDomain

/// 極簡 Mock：`load()` 回放預設集合，`save()` 只記錄收到的內容，不推導狀態。
final class MockCredentialRepository: ICredentialRepository, Sendable {
    private struct State {
        var loadResult: Result<SavedConnections, DomainError>
        var savedHistory: [SavedConnections] = []
        var clearCallCount = 0
    }

    private let state: OSAllocatedUnfairLock<State>

    init(stored: SavedConnections = SavedConnections(), loadResult: Result<SavedConnections, DomainError>? = nil) {
        self.state = OSAllocatedUnfairLock(initialState: State(loadResult: loadResult ?? .success(stored)))
    }

    var savedHistory: [SavedConnections] { state.withLock { $0.savedHistory } }
    var clearCallCount: Int { state.withLock { $0.clearCallCount } }

    func setStored(_ connections: SavedConnections) {
        state.withLock { $0.loadResult = .success(connections) }
    }

    func load() throws -> SavedConnections {
        try state.withLock { try $0.loadResult.get() }
    }

    func save(_ connections: SavedConnections) throws {
        state.withLock { $0.savedHistory.append(connections) }
    }

    func clear() throws {
        state.withLock { $0.clearCallCount += 1 }
    }
}
