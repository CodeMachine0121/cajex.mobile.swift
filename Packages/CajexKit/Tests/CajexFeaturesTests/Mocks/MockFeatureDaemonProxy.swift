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
        var streamedOutputChunks: [Data] = []
        var agentStatus: AgentStatusVo = .running
        var getAgentResult: Result<AgentDto, DomainError>?
        var getAgentDelay: Duration = .zero
        var getAgentCalls: [String] = []
        var sentInputs: [SendAgentInputDto] = []
        /// Each `SendInput` call waits this long before returning, to model a slow mobile link.
        var sendInputDelay: Duration = .zero
        var resizeInputs: [ResizeAgentInputDto] = []
        var agentListSnapshot = AgentListSnapshotDto(agents: [], frozenProjectIds: [])
        var listBoardsResult: Result<[BoardDto], DomainError> = .success([
            BoardDto(boardId: "brd-work", projectId: "p1", name: "work")
        ])
        var openBoardResult: Result<BoardDto, DomainError> = .success(
            BoardDto(boardId: "brd-new", projectId: "p1", name: "release", createdAtUnixMilli: 1_700_000_000_000)
        )
        var closeBoardResult: Result<CloseBoardResultDto, DomainError> = .success(
            CloseBoardResultDto(stoppedAgentIds: [])
        )
        var listBoardsCalls: [(projectId: String, includeClosed: Bool)] = []
        var openBoardCalls: [(projectId: String, name: String)] = []
        var closeBoardCalls: [(projectId: String, boardId: String)] = []
        var pairedEndpoints: [String] = []
    }

    private let state: OSAllocatedUnfairLock<State>

    init(configure: (inout State) -> Void = { _ in }) {
        var initial = State()
        configure(&initial)
        self.state = OSAllocatedUnfairLock(initialState: initial)
    }

    var recorded: State { state.withLock { $0 } }

    func setListBoardsResult(_ result: Result<[BoardDto], DomainError>) {
        state.withLock { $0.listBoardsResult = result }
    }

    func checkHealth(endpoint: DaemonEndpointVo) async throws -> DaemonHealthDto {
        DaemonHealthDto(serving: true, version: "1.2.0", processId: 42)
    }

    func pairDevice(endpoint: DaemonEndpointVo, code: String, deviceName: String, devicePlatform: String) async throws -> IssuedSessionDto {
        state.withLock { $0.pairedEndpoints.append(endpoint.baseURL.absoluteString) }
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

    func listAgents(endpoint: DaemonEndpointVo, accessToken: String, projectId: String) async throws -> AgentListSnapshotDto {
        state.withLock { $0.agentListSnapshot }
    }

    func getAgent(endpoint: DaemonEndpointVo, accessToken: String, agentId: String) async throws -> AgentDto {
        let delay = state.withLock {
            $0.getAgentCalls.append(agentId)
            return $0.getAgentDelay
        }
        if delay > .zero {
            try await Task.sleep(for: delay)
        }
        return try state.withLock {
            if let configured = $0.getAgentResult {
                return try configured.get()
            }
            return AgentDto(agentId: agentId, projectId: "p1", name: "a1", workingDirectory: "/tmp", program: "codex", status: $0.agentStatus)
        }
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
        let delay = state.withLock {
            $0.sentInputs.append(input)
            return $0.sendInputDelay
        }
        try await Task.sleep(for: delay)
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

    func freezeProjects(endpoint: DaemonEndpointVo, accessToken: String, projectId: String?, freezeAll: Bool) async throws -> ProjectFreezeResultDto {
        ProjectFreezeResultDto(projectIds: [], agentCount: 0)
    }

    func thawProjects(endpoint: DaemonEndpointVo, accessToken: String, projectId: String?, thawAll: Bool) async throws -> ProjectFreezeResultDto {
        ProjectFreezeResultDto(projectIds: [], agentCount: 0)
    }

    func listBoards(endpoint: DaemonEndpointVo, accessToken: String, projectId: String, includeClosed: Bool) async throws -> [BoardDto] {
        try state.withLock {
            $0.listBoardsCalls.append((projectId: projectId, includeClosed: includeClosed))
            return try $0.listBoardsResult.get()
        }
    }

    func openBoard(endpoint: DaemonEndpointVo, accessToken: String, projectId: String, name: String) async throws -> BoardDto {
        try state.withLock {
            $0.openBoardCalls.append((projectId: projectId, name: name))
            return try $0.openBoardResult.get()
        }
    }

    func closeBoard(endpoint: DaemonEndpointVo, accessToken: String, projectId: String, boardId: String) async throws -> CloseBoardResultDto {
        try state.withLock {
            $0.closeBoardCalls.append((projectId: projectId, boardId: boardId))
            return try $0.closeBoardResult.get()
        }
    }

    func stopDaemon(endpoint: DaemonEndpointVo, accessToken: String) async throws -> Int32 { 1 }
}
