import Foundation

struct ListChangesRequestWire: Encodable {
    let project: String
    let worktreeId: String
    let range: String
}
