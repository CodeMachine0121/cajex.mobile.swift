import Foundation
import os
import CajexDomain

/// Minimal protocol mock for `IDaemonProxy` used by feature ViewModel tests.
final class MockFeatureDaemonProxy: IDaemonProxy, Sendable {
    struct State: Sendable {
        var fileChangeHandlers: [String: @Sendable () async throws -> FileChangeDto] = [:]
        var defaultFileChangeResult: Result<FileChangeDto, Error> = .success(
            FileChangeDto(
                file: ChangedFileSummaryDto(path: "README.md", kind: .modified, addedLines: 1, removedLines: 0),
                sections: []
            )
        )
        var requestedFileChangePaths: [String] = []
        var startedAgentInputs: [StartAgentInputDto] = []
        var startAgentResult: Result<AgentDto, DomainError>?
    }

    private let state: OSAllocatedUnfairLock<State>

    init(configure: (inout State) -> Void = { _ in }) {
        var initial = State()
        configure(&initial)
        self.state = OSAllocatedUnfairLock(initialState: initial)
    }

    var recorded: State { state.withLock { $0 } }

    func checkHealth(endpoint: DaemonEndpointVo) async throws -> DaemonHealthDto {
        DaemonHealthDto(serving: true, version: "1.2.0", processId: 42)
    }

    func pairDevice(endpoint: DaemonEndpointVo, code: String, deviceName: String, devicePlatform: String) async throws -> IssuedSessionDto {
        throw DomainError.pairingCodeInvalid
    }

    func refreshDeviceToken(endpoint: DaemonEndpointVo, refreshToken: String) async throws -> IssuedSessionDto {
        throw DomainError.unauthenticated("not configured")
    }

    func getRemoteStatus(endpoint: DaemonEndpointVo, accessToken: String) async throws -> RemoteStatusDto {
        RemoteStatusDto(enabled: true, hostname: "cajex", magicDnsName: "", tailscaleIps: [], endpoint: "", currentDevice: nil)
    }

    func revokeDevice(endpoint: DaemonEndpointVo, accessToken: String, deviceId: String) async throws -> PairedDeviceDto {
        PairedDeviceDto(deviceId: deviceId, name: "iPhone", platform: "ios", pairedAtUnixMilli: 0, lastSeenAtUnixMilli: 0, revoked: true)
    }

    func listProjects(endpoint: DaemonEndpointVo, accessToken: String) async throws -> [ProjectDto] { [] }

    func openProject(endpoint: DaemonEndpointVo, accessToken: String, projectId: String) async throws -> ProjectDto {
        ProjectDto(projectId: projectId, name: "Cajex", rootPath: "/repo", isOpen: true, currentBranch: "main")
    }

    func closeProject(endpoint: DaemonEndpointVo, accessToken: String, projectId: String) async throws -> ProjectDto {
        ProjectDto(projectId: projectId, name: "Cajex", rootPath: "/repo", isOpen: false, currentBranch: "main")
    }

    func listWorktrees(endpoint: DaemonEndpointVo, accessToken: String, projectId: String) async throws -> [WorktreeDto] { [] }

    func listChanges(endpoint: DaemonEndpointVo, accessToken: String, projectId: String, worktreeId: String) async throws -> ChangeSummaryDto {
        ChangeSummaryDto(worktreeId: worktreeId, fileCount: 0, addedLines: 0, removedLines: 0, viewedCount: 0, files: [])
    }

    func getFileChange(
        endpoint: DaemonEndpointVo,
        accessToken: String,
        projectId: String,
        worktreeId: String,
        path: String,
        includeLarge: Bool
    ) async throws -> FileChangeDto {
        let handler = state.withLock { state -> (@Sendable () async throws -> FileChangeDto)? in
            state.requestedFileChangePaths.append(path)
            return state.fileChangeHandlers[path]
        }
        if let handler {
            return try await handler()
        }
        return try state.withLock { try $0.defaultFileChangeResult.get() }
    }

    func markViewed(endpoint: DaemonEndpointVo, accessToken: String, projectId: String, worktreeId: String, path: String) async throws {}

    func unmarkViewed(endpoint: DaemonEndpointVo, accessToken: String, projectId: String, worktreeId: String, path: String) async throws {}

    func mergeWorktree(endpoint: DaemonEndpointVo, accessToken: String, worktreeId: String, removeAfterMerge: Bool) async throws -> MergeWorktreeResultDto {
        MergeWorktreeResultDto(merged: true, baseBranch: "main", mergedCommit: "abc", conflictingPaths: [], removed: removeAfterMerge)
    }

    func removeWorktree(endpoint: DaemonEndpointVo, accessToken: String, worktreeId: String, force: Bool) async throws {}

    func listAgents(endpoint: DaemonEndpointVo, accessToken: String, projectId: String) async throws -> AgentListSnapshotDto {
        AgentListSnapshotDto(agents: [], frozenProjectIds: [])
    }

    func getAgent(endpoint: DaemonEndpointVo, accessToken: String, agentId: String) async throws -> AgentDto {
        AgentDto(agentId: agentId, projectId: "p1", name: "a1", workingDirectory: "/tmp", program: "codex", status: .running)
    }

    func startAgent(endpoint: DaemonEndpointVo, accessToken: String, input: StartAgentInputDto) async throws -> AgentDto {
        try state.withLock {
            $0.startedAgentInputs.append(input)
            if let configured = $0.startAgentResult {
                return try configured.get()
            }
            return AgentDto(
                agentId: "new-1",
                projectId: input.projectId,
                name: input.name,
                workingDirectory: input.workingDirectory,
                program: input.program,
                permissionLevel: input.permissionLevel,
                status: .running
            )
        }
    }

    func stopAgent(endpoint: DaemonEndpointVo, accessToken: String, agentId: String) async throws -> AgentDto {
        AgentDto(agentId: agentId, projectId: "p1", name: "a1", workingDirectory: "/tmp", program: "codex", status: .exited)
    }

    func sendAgentInput(endpoint: DaemonEndpointVo, accessToken: String, input: SendAgentInputDto) async throws {}

    func streamAgentOutput(endpoint: DaemonEndpointVo, accessToken: String, agentId: String) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { $0.finish() }
    }

    func freezeProjects(endpoint: DaemonEndpointVo, accessToken: String, projectId: String?, freezeAll: Bool) async throws -> ProjectFreezeResultDto {
        ProjectFreezeResultDto(projectIds: [], agentCount: 0)
    }

    func thawProjects(endpoint: DaemonEndpointVo, accessToken: String, projectId: String?, thawAll: Bool) async throws -> ProjectFreezeResultDto {
        ProjectFreezeResultDto(projectIds: [], agentCount: 0)
    }

    func stopDaemon(endpoint: DaemonEndpointVo, accessToken: String) async throws -> Int32 { 1 }
}
