import Foundation
import CajexDomain

struct DiffLineWire: Decodable {
    let kind: String?
    let oldNumber: Int32?
    let newNumber: Int32?
    let text: String?
    let noFinalNewline: Bool?

    func toDto() -> DiffLineDto {
        let mappedKind: DiffLineKindVo
        switch kind {
        case "LINE_KIND_UNCHANGED": mappedKind = .unchanged
        case "LINE_KIND_REMOVED": mappedKind = .removed
        case "LINE_KIND_ADDED": mappedKind = .added
        default: mappedKind = .unknown
        }
        return DiffLineDto(
            kind: mappedKind,
            oldNumber: oldNumber ?? 0,
            newNumber: newNumber ?? 0,
            text: text ?? "",
            noFinalNewline: noFinalNewline ?? false
        )
    }
}
