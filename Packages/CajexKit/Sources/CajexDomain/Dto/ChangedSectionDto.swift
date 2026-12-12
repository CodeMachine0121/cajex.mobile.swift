import Foundation

/// A single unified diff hunk (`@@ -oldStart,oldCount +newStart,newCount @@`).
public struct ChangedSectionDto: Equatable, Hashable, Sendable {
    public let oldStart: Int32
    public let oldCount: Int32
    public let newStart: Int32
    public let newCount: Int32
    public let lines: [DiffLineDto]

    public init(
        oldStart: Int32,
        oldCount: Int32,
        newStart: Int32,
        newCount: Int32,
        lines: [DiffLineDto]
    ) {
        self.oldStart = oldStart
        self.oldCount = oldCount
        self.newStart = newStart
        self.newCount = newCount
        self.lines = lines
    }

    public var hunkHeader: String {
        "@@ -\(oldStart),\(oldCount) +\(newStart),\(newCount) @@"
    }
}
