import Foundation
import CajexDomain

/// Manages Project listing, Worktree inspection, compact Change summaries, and guarded high-risk actions
/// (Merge Worktree, Remove Worktree, Stop Daemon).
public actor ProjectWorkspaceUseCase {
    private let connectionUseCase: ConnectionUseCase
    private let daemonProxy: any IDaemonProxy
    private var nonIdempotentGuard = NonIdempotentGuardDomain()

    public init(connectionUseCase: ConnectionUseCase, daemonProxy: any IDaemonProxy) {
        self.connectionUseCase = connectionUseCase
        self.daemonProxy = daemonProxy
    }

    public func listProjects() async throws -> [ProjectDto] {
        try await connectionUseCase.executeAuthorized(isIdempotent: true) { endpoint, token in
            try await daemonProxy.listProjects(endpoint: endpoint, accessToken: token)
        }
    }

    public func openProject(projectId: String) async throws -> ProjectDto {
        let key = "open-project:\(projectId)"
        try nonIdempotentGuard.begin(operationKey: key, label: "開啟專案")
        defer { nonIdempotentGuard.finish(operationKey: key) }

        return try await connectionUseCase.executeAuthorized(isIdempotent: true) { endpoint, token in
            try await daemonProxy.openProject(endpoint: endpoint, accessToken: token, projectId: projectId)
        }
    }

    public func closeProject(projectId: String) async throws -> ProjectDto {
        let key = "close-project:\(projectId)"
        try nonIdempotentGuard.begin(operationKey: key, label: "關閉專案")
        defer { nonIdempotentGuard.finish(operationKey: key) }

        return try await connectionUseCase.executeAuthorized(isIdempotent: true) { endpoint, token in
            try await daemonProxy.closeProject(endpoint: endpoint, accessToken: token, projectId: projectId)
        }
    }

    public func listWorktrees(projectId: String) async throws -> [WorktreeDto] {
        try await connectionUseCase.executeAuthorized(isIdempotent: true) { endpoint, token in
            try await daemonProxy.listWorktrees(endpoint: endpoint, accessToken: token, projectId: projectId)
        }
    }

    public func loadChangeSummary(projectId: String, worktreeId: String) async throws -> ChangeSummaryDto {
        try await connectionUseCase.executeAuthorized(isIdempotent: true) { endpoint, token in
            try await daemonProxy.listChanges(endpoint: endpoint, accessToken: token, projectId: projectId, worktreeId: worktreeId)
        }
    }

    public func loadFileChange(
        projectId: String,
        worktreeId: String,
        path: String,
        includeLarge: Bool = false
    ) async throws -> FileChangeDto {
        try await connectionUseCase.executeAuthorized(isIdempotent: true) { endpoint, token in
            try await daemonProxy.getFileChange(
                endpoint: endpoint,
                accessToken: token,
                projectId: projectId,
                worktreeId: worktreeId,
                path: path,
                includeLarge: includeLarge
            )
        }
    }

    public func markFileViewed(projectId: String, worktreeId: String, path: String) async throws {
        try await connectionUseCase.executeAuthorized(isIdempotent: true) { endpoint, token in
            try await daemonProxy.markViewed(
                endpoint: endpoint,
                accessToken: token,
                projectId: projectId,
                worktreeId: worktreeId,
                path: path
            )
        }
    }

    public func unmarkFileViewed(projectId: String, worktreeId: String, path: String) async throws {
        try await connectionUseCase.executeAuthorized(isIdempotent: true) { endpoint, token in
            try await daemonProxy.unmarkViewed(
                endpoint: endpoint,
                accessToken: token,
                projectId: projectId,
                worktreeId: worktreeId,
                path: path
            )
        }
    }

    /// Merges a Worktree into its base branch. Non-idempotent: guarded against duplicate submission & never auto-retried.
    public func mergeWorktree(worktreeId: String, removeAfterMerge: Bool) async throws -> MergeWorktreeResultDto {
        let key = "merge-worktree:\(worktreeId)"
        try nonIdempotentGuard.begin(operationKey: key, label: "合併 Worktree")
        defer { nonIdempotentGuard.finish(operationKey: key) }

        return try await connectionUseCase.executeAuthorized(isIdempotent: false) { endpoint, token in
            try await daemonProxy.mergeWorktree(
                endpoint: endpoint,
                accessToken: token,
                worktreeId: worktreeId,
                removeAfterMerge: removeAfterMerge
            )
        }
    }

    /// Removes a Worktree. Non-idempotent: guarded against duplicate submission & never auto-retried.
    public func removeWorktree(worktreeId: String, force: Bool) async throws {
        let key = "remove-worktree:\(worktreeId)"
        try nonIdempotentGuard.begin(operationKey: key, label: "刪除 Worktree")
        defer { nonIdempotentGuard.finish(operationKey: key) }

        try await connectionUseCase.executeAuthorized(isIdempotent: false) { endpoint, token in
            try await daemonProxy.removeWorktree(endpoint: endpoint, accessToken: token, worktreeId: worktreeId, force: force)
        }
    }

    /// Requests graceful shutdown of the remote Cajex Daemon. Non-idempotent: never auto-retried.
    public func stopDaemon() async throws -> Int32 {
        let key = "stop-daemon"
        try nonIdempotentGuard.begin(operationKey: key, label: "停止本機 Daemon")
        defer { nonIdempotentGuard.finish(operationKey: key) }

        return try await connectionUseCase.executeAuthorized(isIdempotent: false) { endpoint, token in
            try await daemonProxy.stopDaemon(endpoint: endpoint, accessToken: token)
        }
    }
}
