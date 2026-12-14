import Foundation

/// Summary state of one Board tab rendered in the Agents screen Board picker.
public struct BoardTabVo: Equatable, Identifiable, Hashable, Sendable {
    public var id: String { boardId }
    public let boardId: String
    public let name: String
    public let liveCount: Int
    public let hasWarning: Bool
    public let isDone: Bool
    public let isShown: Bool

    public init(
        boardId: String,
        name: String,
        liveCount: Int,
        hasWarning: Bool,
        isDone: Bool,
        isShown: Bool
    ) {
        self.boardId = boardId
        self.name = name
        self.liveCount = max(0, liveCount)
        self.hasWarning = hasWarning
        self.isDone = isDone
        self.isShown = isShown
    }

    public var isMain: Bool {
        boardId.isEmpty
    }

    /// Plain text inside one Board tab: `"name ✓"` when every agent has ended, otherwise `"name N"`.
    public var displayLabel: String {
        if isDone {
            return "\(name) ✓"
        }
        return "\(name) \(liveCount)"
    }
}
