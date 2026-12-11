import Foundation

struct MergeWorktreeWire: Decodable {
    let outcome: String?
    let baseBranch: String?
    let mergedCommit: String?
    let conflictingPaths: [String]?
    let removed: Bool?
}
