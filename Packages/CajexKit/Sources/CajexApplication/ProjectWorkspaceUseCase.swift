import Foundation
import CajexDomain

/// Manages Project listing, Worktree inspection, compact Change summaries, and guarded high-risk actions
/// (Merge Worktree, Remove Worktree, Stop Daemon).
public actor ProjectWorkspaceUseCase {
    private let connectionUseCase: ConnectionUseCase
    private let remoteProxy: any IDaemonRemoteProxy
    private var nonIdempotentGuard = NonIdempotentGuardDomain()

    public init(connectionUseCase: ConnectionUseCase, remoteProxy: any IDaemonRemoteProxy) {
        self.connectionUseCase = connectionUseCase
        self.remoteProxy = remoteProxy
    }

    public func listProjects() async throws -> [ProjectDto] {
        try await connectionUseCase.executeAuthorized(isIdempotent: true) { endpoint, token in
            try await remoteProxy.listProjects(endpoint: endpoint, accessToken: token)
        }
    }

    public func listWorktrees(projectId: String) async throws -> [WorktreeDto] {
        try await connectionUseCase.executeAuthorized(isIdempotent: true) { endpoint, token in
            try await remoteProxy.listWorktrees(endpoint: endpoint, accessToken: token, projectId: projectId)
        }
    }

    public func loadChangeSummary(projectId: String, worktreeId: String) async throws -> ChangeSummaryDto {
        try await connectionUseCase.executeAuthorized(isIdempotent: true) { endpoint, token in
            try await remoteProxy.listChanges(endpoint: endpoint, accessToken: token, projectId: projectId, worktreeId: worktreeId)
        }
    }

    /// Merges a Worktree into its base branch. Non-idempotent: guarded against duplicate submission & never auto-retried.
    public func mergeWorktree(worktreeId: String, removeAfterMerge: Bool) async throws -> MergeWorktreeResultDto {
        let key = "merge-worktree:\(worktreeId)"
        try nonIdempotentGuard.begin(operationKey: key, label: "合併 Worktree")
        defer { nonIdempotentGuard.finish(operationKey: key) }

        return try await connectionUseCase.executeAuthorized(isIdempotent: false) { endpoint, token in
            try await remoteProxy.mergeWorktree(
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
            try await remoteProxy.removeWorktree(endpoint: endpoint, accessToken: token, worktreeId: worktreeId, force: force)
        }
    }

    /// Requests graceful shutdown of the remote Cajex Daemon. Non-idempotent: never auto-retried.
    public func stopDaemon() async throws -> Int32 {
        let key = "stop-daemon"
        try nonIdempotentGuard.begin(operationKey: key, label: "停止本機 Daemon")
        defer { nonIdempotentGuard.finish(operationKey: key) }

        return try await connectionUseCase.executeAuthorized(isIdempotent: false) { endpoint, token in
            try await remoteProxy.stopDaemon(endpoint: endpoint, accessToken: token)
        }
    }
}
