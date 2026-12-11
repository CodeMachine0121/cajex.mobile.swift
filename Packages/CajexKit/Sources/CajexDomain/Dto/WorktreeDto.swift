import Foundation

public struct WorktreeDto: Equatable, Identifiable, Hashable, Sendable {
    public var id: String { worktreeId }
    public let worktreeId: String
    public let projectId: String
    public let ownerName: String
    public let branch: String
    public let baseBranch: String
    public let checkoutPath: String
    public let repositoryPlace: String

    public init(
        worktreeId: String,
        projectId: String,
        ownerName: String,
        branch: String,
        baseBranch: String,
        checkoutPath: String,
        repositoryPlace: String
    ) {
        self.worktreeId = worktreeId
        self.projectId = projectId
        self.ownerName = ownerName
        self.branch = branch
        self.baseBranch = baseBranch
        self.checkoutPath = checkoutPath
        self.repositoryPlace = repositoryPlace
    }
}
