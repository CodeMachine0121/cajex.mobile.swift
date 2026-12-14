import Foundation
import Testing
import CajexDomain
import CajexApplication

@Suite("AgentControlUseCase")
struct AgentControlUseCaseTests {
    private func makeUseCases(
        daemon: MockDaemonProxy,
        repository: MockCredentialRepository,
        node: MockTailscaleNodeProxy = MockTailscaleNodeProxy()
    ) -> AgentControlUseCase {
        let connection = ConnectionUseCase(
            daemonProxy: daemon,
            credentialRepository: repository,
            clockProxy: MockClockProxy(currentDate: fixtureNow),
            tailscaleNodeProxy: node
        )
        return AgentControlUseCase(connectionUseCase: connection, daemonProxy: daemon)
    }

    @Test("送出輸入逾時時，不會自動重送（非冪等）")
    func sendInputIsNeverAutoRetried() async {
        let daemon = MockDaemonProxy { $0.sendInputResult = .failure(.networkTimeout("cellular switch timeout")) }
        let repository = MockCredentialRepository(stored: SavedConnections(credentials: [makeCredential()]))
        let useCase = makeUseCases(daemon: daemon, repository: repository)

        await #expect(throws: DomainError.networkTimeout("cellular switch timeout")) {
            try await useCase.sendInput(input: SendAgentInputDto(agentId: "agent-1", bytes: Data("y".utf8)))
        }
        #expect(daemon.recorded.sendInputCallCount == 1)
    }

    @Test("送出輸入遇到未授權時，只送一次且不嘗試換發 Token")
    func sendInputUnauthenticatedIsNotRetried() async {
        let daemon = MockDaemonProxy { $0.sendInputResult = .failure(.unauthenticated("revoked")) }
        let repository = MockCredentialRepository(stored: SavedConnections(credentials: [makeCredential()]))
        let useCase = makeUseCases(daemon: daemon, repository: repository)

        await #expect(throws: DomainError.unauthenticated("revoked")) {
            try await useCase.sendInput(input: SendAgentInputDto(agentId: "agent-1", bytes: Data("y".utf8)))
        }
        #expect(daemon.recorded.sendInputCallCount == 1)
        #expect(daemon.recorded.refreshedTokens.isEmpty)
    }

    @Test("送出輸入成功時，只呼叫 Daemon 一次")
    func sendInputSucceeds() async throws {
        let daemon = MockDaemonProxy()
        let repository = MockCredentialRepository(stored: SavedConnections(credentials: [makeCredential()]))
        let useCase = makeUseCases(daemon: daemon, repository: repository)

        try await useCase.sendInput(input: SendAgentInputDto(agentId: "agent-1", bytes: Data("y".utf8)))

        #expect(daemon.recorded.sendInputCallCount == 1)
    }

    @Test("調整 PTY 尺寸時，把尺寸原樣交給 Daemon")
    func resizeAgentForwardsSize() async throws {
        let daemon = MockDaemonProxy()
        let repository = MockCredentialRepository(stored: SavedConnections(credentials: [makeCredential()]))
        let useCase = makeUseCases(daemon: daemon, repository: repository)
        let input = ResizeAgentInputDto(agentId: "agent-1", size: TerminalSizeVo(columns: 44, rows: 28))

        try await useCase.resizeAgent(input: input)

        #expect(daemon.recorded.resizeInputs == [input])
    }

    @Test("串流輸出的 PTY 位元組原樣傳遞，不經任何清理")
    func streamOutputPassesRawBytes() async throws {
        let chunks = [Data("\u{1B}[1;3".utf8), Data("2mred\u{1B}[0m".utf8), Data([0xE5, 0xAE]), Data([0x8C])]
        let daemon = MockDaemonProxy { $0.streamedOutputChunks = chunks }
        let repository = MockCredentialRepository(stored: SavedConnections(credentials: [makeCredential()]))
        let useCase = makeUseCases(daemon: daemon, repository: repository)

        var received: [Data] = []
        for try await chunk in try await useCase.streamOutput(agentId: "agent-1") {
            received.append(chunk)
        }

        #expect(received == chunks)
    }

    @Test("串流輸出使用使用中連線的 Token 建立串流上下文")
    func streamOutputRequiresPairedConnection() async {
        let useCase = makeUseCases(daemon: MockDaemonProxy(), repository: MockCredentialRepository())

        await #expect(throws: DomainError.self) {
            _ = try await useCase.streamOutput(agentId: "agent-1")
        }
    }

    @Test("凍結與解除凍結專案（單一專案與全部專案）應正確呼叫 Daemon")
    func freezeAndThawProjects() async throws {
        let daemon = MockDaemonProxy {
            $0.freezeProjectsResult = .success(ProjectFreezeResultDto(projectIds: ["p1"], agentCount: 2))
            $0.thawProjectsResult = .success(ProjectFreezeResultDto(projectIds: ["p1", "p2"], agentCount: 3))
        }
        let repository = MockCredentialRepository(stored: SavedConnections(credentials: [makeCredential()]))
        let useCase = makeUseCases(daemon: daemon, repository: repository)

        let frozen = try await useCase.freezeProjects(projectId: "p1", freezeAll: false)
        let thawed = try await useCase.thawProjects(projectId: nil, thawAll: true)

        #expect(frozen == ProjectFreezeResultDto(projectIds: ["p1"], agentCount: 2))
        #expect(thawed == ProjectFreezeResultDto(projectIds: ["p1", "p2"], agentCount: 3))
        #expect(daemon.recorded.freezeCalls.count == 1)
        #expect(daemon.recorded.freezeCalls.first?.projectId == "p1")
        #expect(daemon.recorded.freezeCalls.first?.all == false)
        #expect(daemon.recorded.thawCalls.count == 1)
        #expect(daemon.recorded.thawCalls.first?.projectId == nil)
        #expect(daemon.recorded.thawCalls.first?.all == true)
    }

    @Test("啟動 Agent 時會依 Program 能力規則正規化不相容的權限等級並保留工作目錄")
    func startAgentNormalizesIncompatiblePermissionLevel() async throws {
        let daemon = MockDaemonProxy()
        let repository = MockCredentialRepository(stored: SavedConnections(credentials: [makeCredential()]))
        let useCase = makeUseCases(daemon: daemon, repository: repository)

        let started = try await useCase.startAgent(
            input: StartAgentInputDto(
                projectId: "p1",
                name: "  coder  ",
                workingDirectory: "  /repo/sub  ",
                program: "opencode",
                permissionLevel: "auto"
            )
        )

        #expect(started.workingDirectory == "/repo/sub")
        #expect(started.permissionLevel == "")
        #expect(daemon.recorded.startedAgentInputs == [
            StartAgentInputDto(
                projectId: "p1",
                name: "coder",
                workingDirectory: "/repo/sub",
                program: "opencode",
                permissionLevel: ""
            )
        ])
    }

    // MARK: - 本機 tailnet 代理失效時，非冪等指令不重送

    enum NonIdempotentCommand: String, Sendable, CaseIterable, CustomTestStringConvertible {
        case sendInput
        case startAgent

        var testDescription: String {
            switch self {
            case .sendInput: return "送出輸入"
            case .startAgent: return "啟動 Agent"
            }
        }
    }

    @Test("非冪等指令打不到本機 tailnet 代理時，不重建節點也不自動重送", arguments: NonIdempotentCommand.allCases)
    func nonIdempotentCommandIsNotRetriedAfterProxyFailure(command: NonIdempotentCommand) async {
        let failure = DomainError.tailnetProxyUnreachable("connection refused")
        let daemon = MockDaemonProxy {
            $0.sendInputResult = .failure(failure)
            $0.startAgentResult = .failure(failure)
        }
        let node = MockTailscaleNodeProxy()
        let repository = MockCredentialRepository(stored: SavedConnections(credentials: [makeCredential()]))
        let useCase = makeUseCases(daemon: daemon, repository: repository, node: node)

        await #expect(throws: failure) {
            switch command {
            case .sendInput:
                try await useCase.sendInput(input: SendAgentInputDto(agentId: "agent-1", bytes: Data("y".utf8)))
            case .startAgent:
                _ = try await useCase.startAgent(
                    input: StartAgentInputDto(projectId: "p1", name: "a1", workingDirectory: "/repo", program: "codex", permissionLevel: "")
                )
            }
        }
        let recorded = daemon.recorded
        #expect(recorded.sendInputCallCount + recorded.startedAgentInputs.count == 1)
        #expect(node.rebuildCallCount == 0)
    }

    @Test("啟動 Agent 時會 trim 並傳遞指定的 Board 名稱")
    func startAgentTrimsAndForwardsBoard() async throws {
        let daemon = MockDaemonProxy()
        let repository = MockCredentialRepository(stored: SavedConnections(credentials: [makeCredential()]))
        let useCase = makeUseCases(daemon: daemon, repository: repository)

        _ = try await useCase.startAgent(
            input: StartAgentInputDto(
                projectId: "p1",
                name: "worker",
                workingDirectory: "/repo",
                program: "codex",
                permissionLevel: "auto",
                board: "  release  "
            )
        )

        #expect(daemon.recorded.startedAgentInputs.first?.board == "release")
    }

    @Test("列出、開啟與關閉 Board 應正確呼叫 Daemon")
    func listOpenAndCloseBoards() async throws {
        let daemon = MockDaemonProxy {
            $0.listBoardsResult = .success([
                BoardDto(boardId: "", projectId: "p1", name: "Main"),
                BoardDto(boardId: "brd-1", projectId: "p1", name: "search"),
            ])
            $0.openBoardResult = .success(BoardDto(boardId: "brd-2", projectId: "p1", name: "release"))
            $0.closeBoardResult = .success(CloseBoardResultDto(stoppedAgentIds: ["a1"]))
        }
        let repository = MockCredentialRepository(stored: SavedConnections(credentials: [makeCredential()]))
        let useCase = makeUseCases(daemon: daemon, repository: repository)

        let boards = try await useCase.listBoards(projectId: "p1")
        let opened = try await useCase.openBoard(input: OpenBoardInputDto(projectId: "p1", name: "  release  "))
        let closed = try await useCase.closeBoard(input: CloseBoardInputDto(projectId: "p1", boardId: "brd-2"))

        #expect(boards.count == 2)
        #expect(opened.boardId == "brd-2")
        #expect(closed == CloseBoardResultDto(stoppedAgentIds: ["a1"]))
        #expect(daemon.recorded.listBoardsCalls.first?.projectId == "p1")
        #expect(daemon.recorded.listBoardsCalls.first?.includeClosed == false)
        #expect(daemon.recorded.openBoardCalls.first?.name == "release")
        #expect(daemon.recorded.closeBoardCalls.first?.boardId == "brd-2")
    }

    @Test("嘗試關閉 Main Board 時，應在本地直接拒絕且不呼叫 Daemon")
    func closeMainBoardIsRefusedLocally() async {
        let daemon = MockDaemonProxy()
        let repository = MockCredentialRepository(stored: SavedConnections(credentials: [makeCredential()]))
        let useCase = makeUseCases(daemon: daemon, repository: repository)

        await #expect(throws: DomainError.failedPrecondition("the Main board cannot be closed")) {
            _ = try await useCase.closeBoard(input: CloseBoardInputDto(projectId: "p1", boardId: ""))
        }
        #expect(daemon.recorded.closeBoardCalls.isEmpty)
    }

    @Test("開啟與關閉 Board 為非冪等操作，遇本機代理失效時不重送")
    func openAndCloseBoardAreNotRetriedAfterProxyFailure() async {
        let failure = DomainError.tailnetProxyUnreachable("connection refused")
        let daemon = MockDaemonProxy {
            $0.openBoardResult = .failure(failure)
            $0.closeBoardResult = .failure(failure)
        }
        let node = MockTailscaleNodeProxy()
        let repository = MockCredentialRepository(stored: SavedConnections(credentials: [makeCredential()]))
        let useCase = makeUseCases(daemon: daemon, repository: repository, node: node)

        await #expect(throws: failure) {
            _ = try await useCase.openBoard(input: OpenBoardInputDto(projectId: "p1", name: "release"))
        }
        await #expect(throws: failure) {
            _ = try await useCase.closeBoard(input: CloseBoardInputDto(projectId: "p1", boardId: "brd-1"))
        }
        #expect(daemon.recorded.openBoardCalls.count == 1)
        #expect(daemon.recorded.closeBoardCalls.count == 1)
        #expect(node.rebuildCallCount == 0)
    }
}
