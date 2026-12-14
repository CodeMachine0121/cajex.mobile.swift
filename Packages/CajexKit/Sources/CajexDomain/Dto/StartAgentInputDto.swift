import Foundation

public struct StartAgentInputDto: Equatable, Sendable {
    public let projectId: String
    public let name: String
    public let workingDirectory: String
    public let program: String
    public let permissionLevel: String
    public let board: String

    public init(
        projectId: String,
        name: String,
        workingDirectory: String = "",
        program: String = "",
        permissionLevel: String = "",
        board: String = ""
    ) {
        self.projectId = projectId
        self.name = name
        self.workingDirectory = workingDirectory
        self.program = program
        self.permissionLevel = permissionLevel
        self.board = board
    }
}
