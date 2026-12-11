import Foundation

/// Network path state reported by the mobile OS (detects Wi-Fi / 4G / 5G switches and offline transitions).
public struct NetworkPathSnapshotVo: Equatable, Sendable {
    public let isSatisfied: Bool
    public let interfaceSummary: String
    public let generation: Int

    public init(isSatisfied: Bool, interfaceSummary: String, generation: Int) {
        self.isSatisfied = isSatisfied
        self.interfaceSummary = interfaceSummary
        self.generation = generation
    }
}
