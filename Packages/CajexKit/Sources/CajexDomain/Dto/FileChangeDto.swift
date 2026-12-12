import Foundation

/// Full unified diff response for one changed file in a worktree (`ChangeService/GetFileChange`).
public struct FileChangeDto: Equatable, Sendable {
    public let file: ChangedFileSummaryDto
    public let sections: [ChangedSectionDto]
    public let linesWithheld: Bool

    public init(
        file: ChangedFileSummaryDto,
        sections: [ChangedSectionDto],
        linesWithheld: Bool = false
    ) {
        self.file = file
        self.sections = sections
        self.linesWithheld = linesWithheld
    }
}
