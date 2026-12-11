import Foundation
import os
import CajexDomain

/// 極簡 Mock：回放預設結果、記錄呼叫次數與參數，不含任何業務邏輯。
final class MockDaemonProxy: IDaemonProxy, Sendable {
    struct State: Sendable {
        var healthResult: Result<DaemonHealthDto, DomainError> = .success(DaemonHealthDto(serving: true, version: "1.2.0", processId: 42))
        var pairResult: Result<IssuedSessionDto, DomainError> = .failure(.pairingCodeInvalid)
        var refreshResult: Result<IssuedSessionDto, DomainError> = .failure(.unauthenticated("not configured"))
        var remoteStatusResult: Result<RemoteStatusDto, DomainError> = .success(
            RemoteStatusDto(enabled: true, hostname: "cajex", magicDnsName: "", tailscaleIps: [], endpoint: "", currentDevice: nil)
        )
        var revokeResult: Result<PairedDeviceDto, DomainError> = .success(
            PairedDeviceDto(deviceId: "", name: "iPhone", platform: "ios", pairedAtUnixMilli: 0, lastSeenAtUnixMilli: 0, revoked: true)
        )
        var listProjectsResults: [Result<[ProjectDto], DomainError>] = [.success([])]
        var sendInputResult: Result<Void, DomainError> = .success(())
        var stopDaemonResult: Result<Int32, DomainError> = .success(1)

        var healthCallCount = 0
        var pairedCodes: [String] = []
        var refreshedTokens: [String] = []
        var revokedDeviceIds: [String] = []
        var remoteStatusAccessTokens: [String] = []
        var listProjectsAccessTokens: [String] = []
        var sendInputCallCount = 0
        var stopDaemonAccessTokens: [String] = []
    }

    private let state: OSAllocatedUnfairLock<State>

    init(configure: (inout State) -> Void = { _ in }) {
        var initial = State()
        configure(&initial)
        self.state = OSAllocatedUnfairLock(initialState: initial)
    }

    var recorded: State { state.withLock { $0 } }

    func checkHealth(endpoint: DaemonEndpointVo) async throws -> DaemonHealthDto {
        try state.withLock {
            $0.healthCallCount += 1
            return try $0.healthResult.get()
        }
    }

    func pairDevice(endpoint: DaemonEndpointVo, code: String, deviceName: String, devicePlatform: String) async throws -> IssuedSessionDto {
        try state.withLock {
            $0.pairedCodes.append(code)
            return try $0.pairResult.get()
        }
    }

    func refreshDeviceToken(endpoint: DaemonEndpointVo, refreshToken: String) async throws -> IssuedSessionDto {
        try state.withLock {
            $0.refreshedTokens.append(refreshToken)
            return try $0.refreshResult.get()
        }
    }

    func getRemoteStatus(endpoint: DaemonEndpointVo, accessToken: String) async throws -> RemoteStatusDto {
        try state.withLock {
            $0.remoteStatusAccessTokens.append(accessToken)
            return try $0.remoteStatusResult.get()
        }
    }

    func revokeDevice(endpoint: DaemonEndpointVo, accessToken: String, deviceId: String) async throws -> PairedDeviceDto {
        try state.withLock {
            $0.revokedDeviceIds.append(deviceId)
            return try $0.revokeResult.get()
        }
    }

    func listProjects(endpoint: DaemonEndpointVo, accessToken: String) async throws -> [ProjectDto] {
        try state.withLock {
            let index = min($0.listProjectsAccessTokens.count, $0.listProjectsResults.count - 1)
            $0.listProjectsAccessTokens.append(accessToken)
            return try $0.listProjectsResults[index].get()
        }
    }

    func listWorktrees(endpoint: DaemonEndpointVo, accessToken: String, projectId: String) async throws -> [WorktreeDto] { [] }

    func listChanges(endpoint: DaemonEndpointVo, accessToken: String, projectId: String, worktreeId: String) async throws -> ChangeSummaryDto {
        ChangeSummaryDto(worktreeId: worktreeId, fileCount: 0, addedLines: 0, removedLines: 0, viewedCount: 0, files: [])
    }

    func mergeWorktree(endpoint: DaemonEndpointVo, accessToken: String, worktreeId: String, removeAfterMerge: Bool) async throws -> MergeWorktreeResultDto {
        MergeWorktreeResultDto(merged: true, baseBranch: "main", mergedCommit: "abc123", conflictingPaths: [], removed: removeAfterMerge)
    }

    func removeWorktree(endpoint: DaemonEndpointVo, accessToken: String, worktreeId: String, force: Bool) async throws {}

    func listAgents(endpoint: DaemonEndpointVo, accessToken: String, projectId: String) async throws -> AgentListSnapshotDto {
        AgentListSnapshotDto(agents: [], frozenProjectIds: [])
    }

    func getAgent(endpoint: DaemonEndpointVo, accessToken: String, agentId: String) async throws -> AgentDto {
        AgentDto(agentId: agentId, projectId: "p1", name: "a1", workingDirectory: "/tmp", program: "codex", status: .running)
    }

    func startAgent(endpoint: DaemonEndpointVo, accessToken: String, input: StartAgentInputDto) async throws -> AgentDto {
        AgentDto(agentId: "new-1", projectId: input.projectId, name: input.name, workingDirectory: input.workingDirectory, program: input.program, status: .running)
    }

    func stopAgent(endpoint: DaemonEndpointVo, accessToken: String, agentId: String) async throws -> AgentDto {
        AgentDto(agentId: agentId, projectId: "p1", name: "a1", workingDirectory: "/tmp", program: "codex", status: .exited)
    }

    func sendAgentInput(endpoint: DaemonEndpointVo, accessToken: String, input: SendAgentInputDto) async throws {
        try state.withLock {
            $0.sendInputCallCount += 1
            try $0.sendInputResult.get()
        }
    }

    func streamAgentOutput(endpoint: DaemonEndpointVo, accessToken: String, agentId: String) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { $0.finish() }
    }

    func stopDaemon(endpoint: DaemonEndpointVo, accessToken: String) async throws -> Int32 {
        try state.withLock {
            $0.stopDaemonAccessTokens.append(accessToken)
            return try $0.stopDaemonResult.get()
        }
    }
}
