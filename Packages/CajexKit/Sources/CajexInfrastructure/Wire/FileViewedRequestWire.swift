import Foundation

struct FileViewedRequestWire: Encodable {
    let project: String
    let worktreeId: String
    let path: String
}
