import Foundation
import CajexDomain

struct ChangedFileWire: Decodable {
    let path: String?
    let oldPath: String?
    let kind: String?
    let binary: Bool?
    let large: Bool?
    let addedLines: Int32?
    let removedLines: Int32?
    let viewed: Bool?
    let changedSinceViewed: Bool?

    func toDto() -> ChangedFileSummaryDto {
        let mappedKind: ChangeKindVo
        switch kind {
        case "CHANGE_KIND_ADDED": mappedKind = .added
        case "CHANGE_KIND_MODIFIED": mappedKind = .modified
        case "CHANGE_KIND_DELETED": mappedKind = .deleted
        case "CHANGE_KIND_RENAMED": mappedKind = .renamed
        default: mappedKind = .unknown
        }
        return ChangedFileSummaryDto(
            path: path ?? "",
            oldPath: oldPath ?? "",
            kind: mappedKind,
            isBinary: binary ?? false,
            isLarge: large ?? false,
            addedLines: addedLines ?? 0,
            removedLines: removedLines ?? 0,
            isViewed: viewed ?? false,
            changedSinceViewed: changedSinceViewed ?? false
        )
    }
}
