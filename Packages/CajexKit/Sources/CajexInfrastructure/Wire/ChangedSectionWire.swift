import Foundation
import CajexDomain

struct ChangedSectionWire: Decodable {
    let oldStart: Int32?
    let oldCount: Int32?
    let newStart: Int32?
    let newCount: Int32?
    let lines: [DiffLineWire]?

    func toDto() -> ChangedSectionDto {
        ChangedSectionDto(
            oldStart: oldStart ?? 0,
            oldCount: oldCount ?? 0,
            newStart: newStart ?? 0,
            newCount: newCount ?? 0,
            lines: (lines ?? []).map { $0.toDto() }
        )
    }
}
