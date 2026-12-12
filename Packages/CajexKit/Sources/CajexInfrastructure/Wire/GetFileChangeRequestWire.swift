import Foundation

struct GetFileChangeRequestWire: Encodable {
    let project: String
    let worktreeId: String
    let path: String
    let range: String
    let ignoreWhitespace: Bool
    let includeLarge: Bool
}
