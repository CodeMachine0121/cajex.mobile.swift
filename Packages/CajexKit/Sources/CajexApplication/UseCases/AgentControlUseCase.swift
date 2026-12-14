import Foundation
import CajexDomain

/// Coordinates Agent monitoring, live output streaming, start/stop lifecycle, and non-idempotent input delivery.
public actor AgentControlUseCase {
    private let connectionUseCase: ConnectionUseCase
    private let daemonProxy: any IDaemonProxy
    private var nonIdempotentGuard = NonIdempotentGuardDomain()

    public init(connectionUseCase: ConnectionUseCase, daemonProxy: any IDaemonProxy) {
        self.connectionUseCase = connectionUseCase
        self.daemonProxy = daemonProxy
    }

    public func listAgents(projectId: String = "") async throws -> AgentListSnapshotDto {
        try await connectionUseCase.executeAuthorized(isIdempotent: true) { endpoint, token in
            try await daemonProxy.listAgents(endpoint: endpoint, accessToken: token, projectId: projectId)
        }
    }

    public func getAgent(agentId: String) async throws -> AgentDto {
        try await connectionUseCase.executeAuthorized(isIdempotent: true) { endpoint, token in
            try await daemonProxy.getAgent(endpoint: endpoint, accessToken: token, agentId: agentId)
        }
    }

    /// Starts a new Agent on the remote host. Guarded against accidental duplicate creation on slow mobile links.
    public func startAgent(input: StartAgentInputDto) async throws -> AgentDto {
        let trimmedProgram = input.program.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedPermission = if let knownProgram = AgentProgramVo(rawValue: trimmedProgram) {
            AgentProgramCapabilityDomain(program: knownProgram)
                .resolveRawPermissionLevel(input.permissionLevel)
        } else {
            input.permissionLevel.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        let normalizedInput = StartAgentInputDto(
            projectId: input.projectId,
            name: input.name.trimmingCharacters(in: .whitespacesAndNewlines),
            workingDirectory: input.workingDirectory.trimmingCharacters(in: .whitespacesAndNewlines),
            program: trimmedProgram,
            permissionLevel: resolvedPermission,
            board: input.board.trimmingCharacters(in: .whitespacesAndNewlines)
        )

        let key = "start-agent:\(normalizedInput.projectId):\(normalizedInput.name)"
        try nonIdempotentGuard.begin(operationKey: key, label: "啟動 Agent")
        defer { nonIdempotentGuard.finish(operationKey: key) }

        return try await connectionUseCase.executeAuthorized(isIdempotent: false) { endpoint, token in
            try await daemonProxy.startAgent(endpoint: endpoint, accessToken: token, input: normalizedInput)
        }
    }

    /// Stops a running Agent. Guarded against duplicate requests and never blindly auto-retried.
    public func stopAgent(agentId: String) async throws -> AgentDto {
        let key = "stop-agent:\(agentId)"
        try nonIdempotentGuard.begin(operationKey: key, label: "停止 Agent")
        defer { nonIdempotentGuard.finish(operationKey: key) }

        return try await connectionUseCase.executeAuthorized(isIdempotent: false) { endpoint, token in
            try await daemonProxy.stopAgent(endpoint: endpoint, accessToken: token, agentId: agentId)
        }
    }

    /// Writes raw terminal bytes (keystrokes, pastes, control sequences) into an Agent PTY.
    /// Strictly non-idempotent: rejects concurrent duplicate submissions and never auto-retries on timeout.
    public func sendInput(input: SendAgentInputDto) async throws {
        let key = "send-input:\(input.agentId)"
        try nonIdempotentGuard.begin(operationKey: key, label: "送出輸入至 Agent")
        defer { nonIdempotentGuard.finish(operationKey: key) }

        try await connectionUseCase.executeAuthorized(isIdempotent: false) { endpoint, token in
            try await daemonProxy.sendAgentInput(endpoint: endpoint, accessToken: token, input: input)
        }
    }

    /// Resizes an Agent's PTY to the viewer's terminal size; the Daemon signals SIGWINCH so full-screen programs redraw.
    /// Setting a size is idempotent, so it may be retried after a token refresh.
    public func resizeAgent(input: ResizeAgentInputDto) async throws {
        try await connectionUseCase.executeAuthorized(isIdempotent: true) { endpoint, token in
            try await daemonProxy.resizeAgent(endpoint: endpoint, accessToken: token, input: input)
        }
    }

    /// Opens a fresh Connect-RPC server output stream of raw PTY bytes for the given Agent: the recent scrollback is
    /// replayed first, then live output (re-called after foreground/network switches).
    public func streamOutput(agentId: String) async throws -> AsyncThrowingStream<Data, Error> {
        let context = try await connectionUseCase.authorizedStreamContext()
        return daemonProxy.streamAgentOutput(endpoint: context.endpoint, accessToken: context.accessToken, agentId: agentId)
    }

    /// Freezes one project (by id/name) or all projects on the active Daemon.
    public func freezeProjects(projectId: String?, freezeAll: Bool = false) async throws -> ProjectFreezeResultDto {
        let key = freezeAll ? "freeze-projects:all" : "freeze-projects:\(projectId ?? "")"
        try nonIdempotentGuard.begin(operationKey: key, label: "凍結專案")
        defer { nonIdempotentGuard.finish(operationKey: key) }

        return try await connectionUseCase.executeAuthorized(isIdempotent: true) { endpoint, token in
            try await daemonProxy.freezeProjects(
                endpoint: endpoint,
                accessToken: token,
                projectId: projectId,
                freezeAll: freezeAll
            )
        }
    }

    /// Thaws one frozen project (by id/name) or all projects on the active Daemon.
    public func thawProjects(projectId: String?, thawAll: Bool = false) async throws -> ProjectFreezeResultDto {
        let key = thawAll ? "thaw-projects:all" : "thaw-projects:\(projectId ?? "")"
        try nonIdempotentGuard.begin(operationKey: key, label: "解除凍結專案")
        defer { nonIdempotentGuard.finish(operationKey: key) }

        return try await connectionUseCase.executeAuthorized(isIdempotent: true) { endpoint, token in
            try await daemonProxy.thawProjects(
                endpoint: endpoint,
                accessToken: token,
                projectId: projectId,
                thawAll: thawAll
            )
        }
    }

    /// Lists open Boards (or all Boards when `includeClosed` is true) for one Project, in open order.
    public func listBoards(projectId: String, includeClosed: Bool = false) async throws -> [BoardDto] {
        try await connectionUseCase.executeAuthorized(isIdempotent: true) { endpoint, token in
            try await daemonProxy.listBoards(
                endpoint: endpoint,
                accessToken: token,
                projectId: projectId,
                includeClosed: includeClosed
            )
        }
    }

    /// Opens a new named Board in a Project. Non-idempotent: guarded against duplicate submissions.
    public func openBoard(input: OpenBoardInputDto) async throws -> BoardDto {
        let trimmedName = input.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = "open-board:\(input.projectId):\(trimmedName.lowercased())"
        try nonIdempotentGuard.begin(operationKey: key, label: "開啟 Board")
        defer { nonIdempotentGuard.finish(operationKey: key) }

        return try await connectionUseCase.executeAuthorized(isIdempotent: false) { endpoint, token in
            try await daemonProxy.openBoard(
                endpoint: endpoint,
                accessToken: token,
                projectId: input.projectId,
                name: trimmedName
            )
        }
    }

    /// Closes an open Board by its identifier and stops every live or queued Agent on it.
    /// A blank identifier names no Board and is refused locally. Non-idempotent: never auto-retried.
    public func closeBoard(input: CloseBoardInputDto) async throws -> CloseBoardResultDto {
        guard !input.boardId.isEmpty else {
            throw DomainError.invalidArgument("there is no board to close")
        }
        let key = "close-board:\(input.projectId):\(input.boardId)"
        try nonIdempotentGuard.begin(operationKey: key, label: "關閉 Board")
        defer { nonIdempotentGuard.finish(operationKey: key) }

        return try await connectionUseCase.executeAuthorized(isIdempotent: false) { endpoint, token in
            try await daemonProxy.closeBoard(
                endpoint: endpoint,
                accessToken: token,
                projectId: input.projectId,
                boardId: input.boardId
            )
        }
    }
}
