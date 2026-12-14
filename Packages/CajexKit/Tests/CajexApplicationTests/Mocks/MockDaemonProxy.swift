import Foundation
import os
import CajexDomain

/// 極簡 Mock：回放預設結果、記錄呼叫次數與參數，不含任何業務邏輯。
final class MockDaemonProxy: IDaemonProxy, Sendable {
    struct State: Sendable {
        var healthResult: Result<DaemonHealthDto, DomainError> = .success(DaemonHealthDto(serving: true, version: "1.2.0", processId: 42))
        /// When set, replayed one per call (the last one repeats) instead of `healthResult`.
        var healthResults: [Result<DaemonHealthDto, DomainError>] = []
        var pairResult: Result<IssuedSessionDto, DomainError> = .failure(.pairingCodeInvalid)
        var refreshResult: Result<IssuedSessionDto, DomainError> = .failure(.unauthenticated("not configured"))
        var remoteStatusResult: Result<RemoteStatusDto, DomainError> = .success(
            RemoteStatusDto(enabled: true, hostname: "cajex", magicDnsName: "", tailscaleIps: [], endpoint: "", currentDevice: nil)
        )
        var revokeResult: Result<PairedDeviceDto, DomainError> = .success(
            PairedDeviceDto(deviceId: "", name: "iPhone", platform: "ios", pairedAtUnixMilli: 0, lastSeenAtUnixMilli: 0, revoked: true)
        )
        var listProjectsResults: [Result<[ProjectDto], DomainError>] = [.success([])]
        var openProjectResult: Result<ProjectDto, DomainError> = .success(
            ProjectDto(projectId: "p1", name: "Cajex", rootPath: "/repo", isOpen: true, currentBranch: "main")
        )
        var closeProjectResult: Result<ProjectDto, DomainError> = .success(
            ProjectDto(projectId: "p1", name: "Cajex", rootPath: "/repo", isOpen: false, currentBranch: "main")
        )
        var fileChangeResult: Result<FileChangeDto, DomainError> = .success(
            FileChangeDto(
                file: ChangedFileSummaryDto(path: "README.md", kind: .modified, addedLines: 1, removedLines: 0),
                sections: []
            )
        )
        var markViewedResult: Result<Void, DomainError> = .success(())
        var unmarkViewedResult: Result<Void, DomainError> = .success(())
        var freezeProjectsResult: Result<ProjectFreezeResultDto, DomainError> = .success(
            ProjectFreezeResultDto(projectIds: ["p1"], agentCount: 1)
        )
        var thawProjectsResult: Result<ProjectFreezeResultDto, DomainError> = .success(
            ProjectFreezeResultDto(projectIds: ["p1"], agentCount: 1)
        )
        var listBoardsResult: Result<[BoardDto], DomainError> = .success([
            BoardDto(boardId: "brd-work", projectId: "p1", name: "work")
        ])
        var openBoardResult: Result<BoardDto, DomainError> = .success(
            BoardDto(boardId: "brd-1", projectId: "p1", name: "release", createdAtUnixMilli: 1_700_000_000_000)
        )
        var closeBoardResult: Result<CloseBoardResultDto, DomainError> = .success(
            CloseBoardResultDto(stoppedAgentIds: [])
        )
        var sendInputResult: Result<Void, DomainError> = .success(())
        var startAgentResult: Result<AgentDto, DomainError>?
        var stopDaemonResult: Result<Int32, DomainError> = .success(1)
        var onCheckHealth: (@Sendable (DaemonEndpointVo) async -> Void)?
        var onRefreshToken: (@Sendable (String) async -> Void)?

        var healthCallCount = 0
        var healthEndpoints: [String] = []
        var pairedCodes: [String] = []
        var refreshedTokens: [String] = []
        var revokedDeviceIds: [String] = []
        var remoteStatusAccessTokens: [String] = []
        var listProjectsAccessTokens: [String] = []
        var openedProjectIds: [String] = []
        var closedProjectIds: [String] = []
        var fileChangePaths: [String] = []
        var fileChangeIncludeLargeFlags: [Bool] = []
        var markedViewedPaths: [String] = []
        var unmarkedViewedPaths: [String] = []
        var freezeCalls: [(projectId: String?, all: Bool)] = []
        var thawCalls: [(projectId: String?, all: Bool)] = []
        var listBoardsCalls: [(projectId: String, includeClosed: Bool)] = []
        var openBoardCalls: [(projectId: String, name: String)] = []
        var closeBoardCalls: [(projectId: String, boardId: String)] = []
        var sendInputCallCount = 0
        var sentInputs: [SendAgentInputDto] = []
        var resizeInputs: [ResizeAgentInputDto] = []
        var streamedOutputChunks: [Data] = []
        var startedAgentInputs: [StartAgentInputDto] = []
        var stopDaemonAccessTokens: [String] = []
    }

    private let state: OSAllocatedUnfairLock<State>

    init(configure: (inout State) -> Void = { _ in }) {
        var initial = State()
        configure(&initial)
        self.state = OSAllocatedUnfairLock(initialState: initial)
    }

    var recorded: State { state.withLock { $0 } }

    /// Replaces the replayed health results mid-test (e.g. once the app returns from the background).
    func setHealthResults(_ results: [Result<DaemonHealthDto, DomainError>]) {
        state.withLock { $0.healthResults = results }
    }

    func checkHealth(endpoint: DaemonEndpointVo) async throws -> DaemonHealthDto {
        let hook = state.withLock {
            $0.healthCallCount += 1
            $0.healthEndpoints.append(endpoint.baseURL.absoluteString)
            return $0.onCheckHealth
        }
        if let hook {
            await hook(endpoint)
        }
        return try state.withLock {
            guard !$0.healthResults.isEmpty else { return try $0.healthResult.get() }
            return try $0.healthResults[min($0.healthCallCount, $0.healthResults.count) - 1].get()
        }
    }

    func pairDevice(endpoint: DaemonEndpointVo, code: String, deviceName: String, devicePlatform: String) async throws -> IssuedSessionDto {
        try state.withLock {
            $0.pairedCodes.append(code)
            return try $0.pairResult.get()
        }
    }

    func refreshDeviceToken(endpoint: DaemonEndpointVo, refreshToken: String) async throws -> IssuedSessionDto {
        let hook = state.withLock {
            $0.refreshedTokens.append(refreshToken)
            return $0.onRefreshToken
        }
        if let hook {
            await hook(refreshToken)
        }
        return try state.withLock { try $0.refreshResult.get() }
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

    func openProject(endpoint: DaemonEndpointVo, accessToken: String, projectId: String) async throws -> ProjectDto {
        try state.withLock {
            $0.openedProjectIds.append(projectId)
            return try $0.openProjectResult.get()
        }
    }

    func closeProject(endpoint: DaemonEndpointVo, accessToken: String, projectId: String) async throws -> ProjectDto {
        try state.withLock {
            $0.closedProjectIds.append(projectId)
            return try $0.closeProjectResult.get()
        }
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
        try state.withLock {
            $0.fileChangePaths.append(path)
            $0.fileChangeIncludeLargeFlags.append(includeLarge)
            return try $0.fileChangeResult.get()
        }
    }

    func markViewed(endpoint: DaemonEndpointVo, accessToken: String, projectId: String, worktreeId: String, path: String) async throws {
        try state.withLock {
            $0.markedViewedPaths.append(path)
            try $0.markViewedResult.get()
        }
    }

    func unmarkViewed(endpoint: DaemonEndpointVo, accessToken: String, projectId: String, worktreeId: String, path: String) async throws {
        try state.withLock {
            $0.unmarkedViewedPaths.append(path)
            try $0.unmarkViewedResult.get()
        }
    }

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

    func sendAgentInput(endpoint: DaemonEndpointVo, accessToken: String, input: SendAgentInputDto) async throws {
        try state.withLock {
            $0.sendInputCallCount += 1
            $0.sentInputs.append(input)
            try $0.sendInputResult.get()
        }
    }

    func resizeAgent(endpoint: DaemonEndpointVo, accessToken: String, input: ResizeAgentInputDto) async throws {
        state.withLock { $0.resizeInputs.append(input) }
    }

    func streamAgentOutput(endpoint: DaemonEndpointVo, accessToken: String, agentId: String) -> AsyncThrowingStream<Data, Error> {
        let chunks = state.withLock { $0.streamedOutputChunks }
        return AsyncThrowingStream { continuation in
            for chunk in chunks {
                continuation.yield(chunk)
            }
            continuation.finish()
        }
    }

    func freezeProjects(
        endpoint: DaemonEndpointVo,
        accessToken: String,
        projectId: String?,
        freezeAll: Bool
    ) async throws -> ProjectFreezeResultDto {
        try state.withLock {
            $0.freezeCalls.append((projectId: projectId, all: freezeAll))
            return try $0.freezeProjectsResult.get()
        }
    }

    func thawProjects(
        endpoint: DaemonEndpointVo,
        accessToken: String,
        projectId: String?,
        thawAll: Bool
    ) async throws -> ProjectFreezeResultDto {
        try state.withLock {
            $0.thawCalls.append((projectId: projectId, all: thawAll))
            return try $0.thawProjectsResult.get()
        }
    }

    func listBoards(
        endpoint: DaemonEndpointVo,
        accessToken: String,
        projectId: String,
        includeClosed: Bool
    ) async throws -> [BoardDto] {
        try state.withLock {
            $0.listBoardsCalls.append((projectId: projectId, includeClosed: includeClosed))
            return try $0.listBoardsResult.get()
        }
    }

    func openBoard(
        endpoint: DaemonEndpointVo,
        accessToken: String,
        projectId: String,
        name: String
    ) async throws -> BoardDto {
        try state.withLock {
            $0.openBoardCalls.append((projectId: projectId, name: name))
            return try $0.openBoardResult.get()
        }
    }

    func closeBoard(
        endpoint: DaemonEndpointVo,
        accessToken: String,
        projectId: String,
        boardId: String
    ) async throws -> CloseBoardResultDto {
        try state.withLock {
            $0.closeBoardCalls.append((projectId: projectId, boardId: boardId))
            return try $0.closeBoardResult.get()
        }
    }

    func stopDaemon(endpoint: DaemonEndpointVo, accessToken: String) async throws -> Int32 {
        try state.withLock {
            $0.stopDaemonAccessTokens.append(accessToken)
            return try $0.stopDaemonResult.get()
        }
    }
}
