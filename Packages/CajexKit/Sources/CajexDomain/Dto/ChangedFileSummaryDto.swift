import Foundation

public struct ChangedFileSummaryDto: Equatable, Identifiable, Sendable {
    public var id: String { path }
    public let path: String
    public let oldPath: String
    public let kind: ChangeKindVo
    public let isBinary: Bool
    public let addedLines: Int32
    public let removedLines: Int32
    public let isViewed: Bool

    public init(
        path: String,
        oldPath: String = "",
        kind: ChangeKindVo,
        isBinary: Bool = false,
        addedLines: Int32,
        removedLines: Int32,
        isViewed: Bool = false
    ) {
        self.path = path
        self.oldPath = oldPath
        self.kind = kind
        self.isBinary = isBinary
        self.addedLines = addedLines
        self.removedLines = removedLines
        self.isViewed = isViewed
    }
}
