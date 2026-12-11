import Foundation

public struct MergeWorktreeResultDto: Equatable, Sendable {
    public let merged: Bool
    public let baseBranch: String
    public let mergedCommit: String
    public let conflictingPaths: [String]
    public let removed: Bool

    public init(merged: Bool, baseBranch: String, mergedCommit: String, conflictingPaths: [String], removed: Bool) {
        self.merged = merged
        self.baseBranch = baseBranch
        self.mergedCommit = mergedCommit
        self.conflictingPaths = conflictingPaths
        self.removed = removed
    }
}
