import Foundation

/// Input payload for opening a new Board in a Project.
public struct OpenBoardInputDto: Equatable, Sendable {
    public let projectId: String
    public let name: String

    public init(projectId: String, name: String) {
        self.projectId = projectId
        self.name = name
    }
}
