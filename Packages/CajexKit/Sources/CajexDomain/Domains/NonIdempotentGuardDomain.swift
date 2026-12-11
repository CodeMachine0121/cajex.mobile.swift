import Foundation

/// Guards non-idempotent side-effecting operations (sending input bytes, starting agents, merging/removing worktrees,
/// stopping daemon) against blind automatic retries or accidental duplicate taps on unstable mobile networks.
public struct NonIdempotentGuardDomain: Equatable, Sendable {
    private var inFlightKeys: Set<String>

    public init(inFlightKeys: Set<String> = []) {
        self.inFlightKeys = inFlightKeys
    }

    public mutating func begin(operationKey: String, label: String) throws {
        if inFlightKeys.contains(operationKey) {
            throw DomainError.duplicateOperationInFlight(label)
        }
        inFlightKeys.insert(operationKey)
    }

    public mutating func finish(operationKey: String) {
        inFlightKeys.remove(operationKey)
    }

    public func isInFlight(operationKey: String) -> Bool {
        inFlightKeys.contains(operationKey)
    }
}
