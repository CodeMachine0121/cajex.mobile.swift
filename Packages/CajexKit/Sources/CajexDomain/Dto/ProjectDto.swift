import Foundation

public struct ProjectDto: Equatable, Identifiable, Hashable, Sendable {
    public var id: String { projectId }
    public let projectId: String
    public let name: String
    public let rootPath: String
    public let isOpen: Bool
    public let currentBranch: String

    public init(projectId: String, name: String, rootPath: String, isOpen: Bool, currentBranch: String) {
        self.projectId = projectId
        self.name = name
        self.rootPath = rootPath
        self.isOpen = isOpen
        self.currentBranch = currentBranch
    }
}
