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

public enum ChangeKindVo: String, Equatable, Sendable {
    case added
    case modified
    case deleted
    case renamed
    case unknown
}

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

public struct MergeWorktreeResultDto: Equatable, Sendable {
    public let merged: Bool
    public let baseBranch: String
    public let mergedCommit: String
    public let conflictingPaths: [String]
    public let removed: Bool

    public init(merged: Bool, baseBranch: String, mergedCommit: String, conflictingPaths: [String], removed: Bool) {
        self.merged = merged
        self.baseBranch = baseBranch
        self.mergedCommit = mergedCommit
        self.conflictingPaths = conflictingPaths
        self.removed = removed
    }
}
