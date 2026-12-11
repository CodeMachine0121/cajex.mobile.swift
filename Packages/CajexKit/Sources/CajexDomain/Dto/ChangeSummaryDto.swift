import Foundation

public struct ChangeSummaryDto: Equatable, Sendable {
    public let worktreeId: String
    public let fileCount: Int32
    public let addedLines: Int32
    public let removedLines: Int32
    public let viewedCount: Int32
    public let files: [ChangedFileSummaryDto]

    public init(
        worktreeId: String,
        fileCount: Int32,
        addedLines: Int32,
        removedLines: Int32,
        viewedCount: Int32,
        files: [ChangedFileSummaryDto]
    ) {
        self.worktreeId = worktreeId
        self.fileCount = fileCount
        self.addedLines = addedLines
        self.removedLines = removedLines
        self.viewedCount = viewedCount
        self.files = files
    }
}
