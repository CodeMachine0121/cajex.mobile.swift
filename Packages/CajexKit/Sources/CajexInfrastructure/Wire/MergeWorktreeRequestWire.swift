import Foundation

struct MergeWorktreeRequestWire: Encodable {
    let worktreeId: String
    let remove: Bool
}
