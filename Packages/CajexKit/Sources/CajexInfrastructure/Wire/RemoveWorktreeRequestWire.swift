import Foundation

struct RemoveWorktreeRequestWire: Encodable {
    let worktreeId: String
    let force: Bool
}
