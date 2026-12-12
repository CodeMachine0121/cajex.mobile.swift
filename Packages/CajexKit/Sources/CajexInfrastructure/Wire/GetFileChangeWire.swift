import Foundation
import CajexDomain

struct GetFileChangeWire: Decodable {
    let file: ChangedFileWire?
    let sections: [ChangedSectionWire]?
    let linesWithheld: Bool?

    func toDto(fallbackPath: String) -> FileChangeDto {
        let resolvedFile = file?.toDto() ?? ChangedFileSummaryDto(
            path: fallbackPath,
            kind: .unknown,
            addedLines: 0,
            removedLines: 0
        )
        return FileChangeDto(
            file: resolvedFile,
            sections: (sections ?? []).map { $0.toDto() },
            linesWithheld: linesWithheld ?? false
        )
    }
}
