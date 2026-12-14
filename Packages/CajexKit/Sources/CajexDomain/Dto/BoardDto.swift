import Foundation

/// One Board inside a Project. The virtual Main Board has an empty `boardId` and is never closed.
public struct BoardDto: Equatable, Identifiable, Hashable, Sendable {
    public var id: String { boardId }
    public let boardId: String
    public let projectId: String
    public let name: String
    public let createdAtUnixMilli: Int64
    public let closedAtUnixMilli: Int64

    public init(
        boardId: String,
        projectId: String = "",
        name: String,
        createdAtUnixMilli: Int64 = 0,
        closedAtUnixMilli: Int64 = 0
    ) {
        self.boardId = boardId
        self.projectId = projectId
        self.name = name
        self.createdAtUnixMilli = createdAtUnixMilli
        self.closedAtUnixMilli = closedAtUnixMilli
    }

    public var isMain: Bool {
        boardId.isEmpty
    }

    public var isClosed: Bool {
        closedAtUnixMilli > 0
    }
}
