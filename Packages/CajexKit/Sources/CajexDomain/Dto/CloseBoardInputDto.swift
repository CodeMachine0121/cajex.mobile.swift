import Foundation

/// Input payload for closing an open Board by its identifier.
public struct CloseBoardInputDto: Equatable, Sendable {
    public let projectId: String
    public let boardId: String

    public init(projectId: String, boardId: String) {
        self.projectId = projectId
        self.boardId = boardId
    }
}
