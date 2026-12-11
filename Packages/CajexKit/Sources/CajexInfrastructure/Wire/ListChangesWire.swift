import Foundation

struct ListChangesWire: Decodable {
    let files: [ChangedFileWire]?
    let fileCount: Int32?
    let addedLines: Int32?
    let removedLines: Int32?
    let viewedCount: Int32?
}
