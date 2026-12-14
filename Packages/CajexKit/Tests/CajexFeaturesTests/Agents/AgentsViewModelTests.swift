import Foundation
import Testing
import CajexDomain
import CajexApplication
import CajexFeatures

@Suite("AgentsViewModel")
@MainActor
struct AgentsViewModelTests {
    private let baseNow = Date(timeIntervalSince1970: 1_700_000_000)

    private func makeViewModel(daemon: MockFeatureDaemonProxy = MockFeatureDaemonProxy()) async -> AgentsViewModel {
        let nowMilli = Int64(baseNow.timeIntervalSince1970 * 1000)
        let credential = DeviceCredential(
            endpointURLString: "http://100.64.0.10:41643",
            deviceId: "dev-1",
            deviceName: "iPhone",
            devicePlatform: "ios",
            accessToken: "cjx_at",
            accessTokenExpiresAtUnixMilli: nowMilli + 3_600_000,
            refreshToken: "cjx_rt",
            refreshTokenExpiresAtUnixMilli: nowMilli + 86_400_000,
            pairedAtUnixMilli: nowMilli
        )
        let connectionUseCase = ConnectionUseCase(
            daemonProxy: daemon,
            credentialRepository: MockFeatureCredentialRepository(stored: SavedConnections(credentials: [credential])),
            clockProxy: MockFeatureClockProxy(currentDate: baseNow),
            tailscaleNodeProxy: MockFeatureTailscaleNodeProxy()
        )
        let connectionViewModel = ConnectionViewModel(
            connectionUseCase: connectionUseCase,
            workspaceUseCase: ProjectWorkspaceUseCase(connectionUseCase: connectionUseCase, daemonProxy: daemon),
            tailscaleNodeUseCase: TailscaleNodeUseCase(tailscaleNodeProxy: MockFeatureTailscaleNodeProxy()),
            networkPathMonitor: MockFeatureNetworkPathMonitor()
        )
        await connectionViewModel.reloadConnections()
        await connectionViewModel.refreshConnection(markReconnecting: false, reason: nil)
        return AgentsViewModel(
            agentUseCase: AgentControlUseCase(connectionUseCase: connectionUseCase, daemonProxy: daemon),
            connectionViewModel: connectionViewModel,
            scopedProjectId: "p1"
        )
    }

    struct StartScenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let project: ProjectDto?
        let expected: Bool
    }

    nonisolated static let startScenarios: [StartScenario] = [
        .init(
            testDescription: "已開啟的專案，可啟動 Agent",
            project: ProjectDto(projectId: "p1", name: "app", rootPath: "/src/app", isOpen: true, currentBranch: "main"),
            expected: true
        ),
        .init(
            testDescription: "已關閉的專案，Daemon 會拒絕啟動，不提供入口",
            project: ProjectDto(projectId: "p1", name: "app", rootPath: "/src/app", isOpen: false, currentBranch: "main"),
            expected: false
        ),
        .init(testDescription: "未選取專案時，不提供入口", project: nil, expected: false),
    ]

    @Test("只有已開啟的專案才提供啟動 Agent 入口", arguments: startScenarios)
    func canStartAgent(scenario: StartScenario) async {
        let viewModel = await makeViewModel()
        await viewModel.reload()
        #expect(viewModel.canStartAgent(in: scenario.project) == scenario.expected)
    }

    @Test("專案沒有任何 Board 時，不提供啟動 Agent 入口，也不顯示沒有 Board 的舊 Agent")
    func noBoardsOffersNoStartAndHidesBoardlessAgents() async {
        let project = ProjectDto(projectId: "p1", name: "app", rootPath: "/src/app", isOpen: true, currentBranch: "main")
        let daemon = MockFeatureDaemonProxy {
            $0.listBoardsResult = .success([])
            $0.agentListSnapshot = AgentListSnapshotDto(
                agents: [AgentDto(agentId: "legacy", projectId: "p1", name: "legacy", workingDirectory: "/tmp", program: "codex", status: .running)],
                frozenProjectIds: []
            )
        }
        let viewModel = await makeViewModel(daemon: daemon)
        await viewModel.reload()

        #expect(viewModel.boardTabs.isEmpty)
        #expect(viewModel.shownBoard == nil)
        #expect(!viewModel.canStartAgent(in: project))
        #expect(!viewModel.canCloseShownBoard)
        #expect(viewModel.activeAgents(matching: .all).isEmpty)
        #expect(viewModel.totalRunningAgentsCount == 1)
    }

    @Test("重新載入時會帶入其他端（桌面 TUI、CLI）新開的 Board，並可切換過去")
    func reloadPicksUpBoardsOpenedElsewhere() async {
        let work = BoardDto(boardId: "brd-work", projectId: "p1", name: "work", createdAtUnixMilli: 100)
        let desktop = BoardDto(boardId: "brd-desk", projectId: "p1", name: "desktop", createdAtUnixMilli: 200)
        let daemon = MockFeatureDaemonProxy {
            $0.listBoardsResult = .success([work])
            $0.agentListSnapshot = AgentListSnapshotDto(
                agents: [AgentDto(agentId: "d1", projectId: "p1", name: "desk-lead", workingDirectory: "/tmp", program: "codex", status: .running, boardId: "brd-desk", boardName: "desktop")],
                frozenProjectIds: []
            )
        }
        let viewModel = await makeViewModel(daemon: daemon)
        await viewModel.reload()
        #expect(viewModel.boards.map(\.name) == ["work"])

        daemon.setListBoardsResult(.success([work, desktop]))
        await viewModel.reload()
        #expect(viewModel.boards.map(\.name) == ["work", "desktop"])
        #expect(viewModel.shownBoardId == "brd-work")

        viewModel.selectBoard(id: "brd-desk")
        #expect(viewModel.activeAgents(matching: .all).map(\.agentId) == ["d1"])
    }

    struct ListScenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let statuses: [AgentStatusVo]
        let filter: AgentListFilterVo
        let expectedActiveIds: [String]
        let expectedEndedIds: [String]
    }

    nonisolated static let listScenarios: [ListScenario] = [
        .init(
            testDescription: "預設（全部）只列進行中的 Agent，已結束的另放",
            statuses: [.running, .exited, .queued, .frozen, .starting, .exited],
            filter: .all,
            expectedActiveIds: ["a0", "a2", "a3", "a4"],
            expectedEndedIds: ["a1", "a5"]
        ),
        .init(
            testDescription: "執行中篩選：只列執行中與啟動中",
            statuses: [.running, .exited, .queued, .starting],
            filter: .running,
            expectedActiveIds: ["a0", "a3"],
            expectedEndedIds: ["a1"]
        ),
        .init(
            testDescription: "排隊中篩選：只列排隊中與已凍結",
            statuses: [.queued, .frozen, .running, .exited],
            filter: .queued,
            expectedActiveIds: ["a0", "a1"],
            expectedEndedIds: ["a3"]
        ),
        .init(
            testDescription: "全部都已結束時，進行中清單為空",
            statuses: [.exited, .exited],
            filter: .all,
            expectedActiveIds: [],
            expectedEndedIds: ["a0", "a1"]
        ),
        .init(
            testDescription: "未知狀態不被隱藏",
            statuses: [.unknown],
            filter: .all,
            expectedActiveIds: ["a0"],
            expectedEndedIds: []
        ),
    ]

    @Test("Agent 清單預設只顯示進行中的 Agent，已結束的分開列出", arguments: listScenarios)
    func partitionsActiveAndEnded(scenario: ListScenario) async {
        let agents = scenario.statuses.enumerated().map { index, status in
            AgentDto(agentId: "a\(index)", projectId: "p1", name: "a\(index)", workingDirectory: "/tmp", program: "codex", status: status, boardId: "brd-work", boardName: "work")
        }
        let daemon = MockFeatureDaemonProxy {
            $0.agentListSnapshot = AgentListSnapshotDto(agents: agents, frozenProjectIds: [])
        }
        let viewModel = await makeViewModel(daemon: daemon)

        await viewModel.reload()

        #expect(viewModel.activeAgents(matching: scenario.filter).map(\.agentId) == scenario.expectedActiveIds)
        #expect(viewModel.endedAgents.map(\.agentId) == scenario.expectedEndedIds)
    }

    @Test("選擇 Board 後只顯示該 Board 的 Agent，且啟動新 Agent 帶入目前顯示的 Board")
    func boardSelectionFiltersAgentsAndStartsOnShownBoard() async {
        let project = ProjectDto(projectId: "p1", name: "app", rootPath: "/src/app", isOpen: true, currentBranch: "main")
        let daemon = MockFeatureDaemonProxy {
            $0.listBoardsResult = .success([
                BoardDto(boardId: "brd-1", projectId: "p1", name: "search", createdAtUnixMilli: 100),
                BoardDto(boardId: "brd-2", projectId: "p1", name: "billing", createdAtUnixMilli: 200),
            ])
            $0.agentListSnapshot = AgentListSnapshotDto(
                agents: [
                    AgentDto(agentId: "m1", projectId: "p1", name: "legacy-main", workingDirectory: "/tmp", program: "codex", status: .running, boardId: "", boardName: ""),
                    AgentDto(agentId: "s1", projectId: "p1", name: "search-lead", workingDirectory: "/tmp", program: "codex", status: .running, boardId: "brd-1", boardName: "search"),
                    AgentDto(agentId: "s2", projectId: "p1", name: "search-done", workingDirectory: "/tmp", program: "codex", status: .exited, exitCode: 0, exitReason: .processExited, boardId: "brd-1", boardName: "search"),
                    AgentDto(agentId: "b1", projectId: "p1", name: "billing-done", workingDirectory: "/tmp", program: "codex", status: .exited, exitCode: 1, exitReason: .processExited, boardId: "brd-2", boardName: "billing"),
                ],
                frozenProjectIds: []
            )
        }
        let viewModel = await makeViewModel(daemon: daemon)
        await viewModel.reload()

        #expect(viewModel.boardTabs.map(\.displayLabel) == ["search 1", "billing ✓"])
        #expect(viewModel.boardTabs.first(where: { $0.boardId == "brd-2" })?.hasWarning == true)
        #expect(viewModel.shownBoardId == "brd-1")

        viewModel.selectBoard(id: "brd-2")
        #expect(viewModel.activeAgents(matching: .all).isEmpty)
        #expect(viewModel.endedAgents.map(\.agentId) == ["b1"])

        viewModel.selectBoard(id: "brd-1")
        #expect(viewModel.activeAgents(matching: .all).map(\.agentId) == ["s1"])
        #expect(viewModel.endedAgents.map(\.agentId) == ["s2"])
        #expect(viewModel.canCloseShownBoard)

        let startVM = viewModel.makeStartAgentViewModel(for: project)
        #expect(startVM.boardDisplayName == "search")
        let started = await startVM.submit()
        #expect(started)
        #expect(daemon.recorded.startedAgentInputs.first?.board == "search")
    }

    @Test("開啟與關閉 Board：開啟後立即切換顯示；關閉以 boardId 呼叫並拒絕空的 boardId")
    func openAndCloseBoardBehaviour() async {
        let daemon = MockFeatureDaemonProxy {
            $0.listBoardsResult = .success([
                BoardDto(boardId: "brd-1", projectId: "p1", name: "search", createdAtUnixMilli: 100),
            ])
            $0.openBoardResult = .success(BoardDto(boardId: "brd-2", projectId: "p1", name: "release", createdAtUnixMilli: 200))
            $0.closeBoardResult = .success(CloseBoardResultDto(stoppedAgentIds: ["a1"]))
        }
        let viewModel = await makeViewModel(daemon: daemon)
        await viewModel.reload()

        let opened = await viewModel.openBoard(name: "  release  ")
        #expect(opened?.boardId == "brd-2")
        #expect(viewModel.shownBoardId == "brd-2")
        #expect(viewModel.boards.map(\.name) == ["search", "release"])

        let closedBlank = await viewModel.closeBoard(boardId: "")
        #expect(!closedBlank)
        #expect(daemon.recorded.closeBoardCalls.isEmpty)

        let closedRelease = await viewModel.closeBoard(boardId: "brd-2")
        #expect(closedRelease)
        #expect(daemon.recorded.closeBoardCalls.first?.boardId == "brd-2")
        #expect(viewModel.shownBoardId == "brd-1")
    }

    @Test("從深層連結或通知開啟指定 Agent 時，自動切換至該 Agent 所屬的 Board")
    func openAgentSelectsAgentsBoard() async {
        let targetAgent = AgentDto(
            agentId: "b-lead",
            projectId: "p1",
            name: "billing-lead",
            workingDirectory: "/tmp",
            program: "codex",
            status: .running,
            boardId: "brd-2",
            boardName: "billing"
        )
        let daemon = MockFeatureDaemonProxy {
            $0.listBoardsResult = .success([
                BoardDto(boardId: "brd-1", projectId: "p1", name: "search", createdAtUnixMilli: 100),
                BoardDto(boardId: "brd-2", projectId: "p1", name: "billing", createdAtUnixMilli: 200),
            ])
            $0.agentListSnapshot = AgentListSnapshotDto(agents: [], frozenProjectIds: [])
            $0.getAgentResult = .success(targetAgent)
        }
        let viewModel = await makeViewModel(daemon: daemon)
        await viewModel.reload()
        #expect(viewModel.shownBoardId == "brd-1")

        let resolved = await viewModel.openAgent(agentId: "b-lead")

        #expect(resolved?.agentId == "b-lead")
        #expect(viewModel.shownBoardId == "brd-2")
    }

    @Test("深層連結在非同步解析完成前不會被提前消耗，重複觸發不重複執行，且跨專案可正確切換並選取該 Agent 的 Board")
    func deepLinkConsumedOnlyAfterOpenAgentAndDeduplicated() async {
        let remoteAgent = AgentDto(
            agentId: "doc-1",
            projectId: "docs",
            name: "docs-lead",
            workingDirectory: "/docs",
            program: "codex",
            status: .running,
            boardId: "brd-docs",
            boardName: "migration"
        )
        let daemon = MockFeatureDaemonProxy {
            $0.listBoardsResult = .success([
                BoardDto(boardId: "brd-work", projectId: "p1", name: "work", createdAtUnixMilli: 50),
                BoardDto(boardId: "brd-docs", projectId: "docs", name: "migration", createdAtUnixMilli: 100),
            ])
            $0.agentListSnapshot = AgentListSnapshotDto(agents: [], frozenProjectIds: [])
            $0.getAgentResult = .success(remoteAgent)
            $0.getAgentDelay = .milliseconds(40)
        }
        let viewModel = await makeViewModel(daemon: daemon)
        await viewModel.reload()
        #expect(viewModel.scopedProjectId == "p1")
        #expect(viewModel.shownBoardId == "brd-work")

        viewModel.enqueueDeepLink(.agent(agentId: "doc-1"))
        #expect(viewModel.pendingDeepLink == .agent(agentId: "doc-1"))

        async let firstResolution = viewModel.resolvePendingDeepLinkIfReady()
        // Wait briefly so the first resolution is awaiting GetAgent, then verify link is not yet cleared
        // and a concurrent trigger (e.g. reconnectEpoch finishing) does not double-run it.
        try? await Task.sleep(for: .milliseconds(10))
        #expect(viewModel.pendingDeepLink == .agent(agentId: "doc-1"))
        let concurrentResolution = await viewModel.resolvePendingDeepLinkIfReady()
        #expect(concurrentResolution == nil)

        let resolved = await firstResolution
        #expect(resolved?.agentId == "doc-1")
        #expect(viewModel.pendingDeepLink == nil)
        #expect(viewModel.scopedProjectId == "docs")
        #expect(viewModel.shownBoardId == "brd-docs")
        #expect(daemon.recorded.getAgentCalls == ["doc-1"])

        // A later trigger after consumption sees live nil state and does nothing.
        let repeatResolution = await viewModel.resolvePendingDeepLinkIfReady()
        #expect(repeatResolution == nil)
        #expect(daemon.recorded.getAgentCalls == ["doc-1"])
    }

    @Test("ListBoards 失敗時顯示錯誤訊息，不顯示 Board、不提供啟動，但保留凍結狀態")
    func listBoardsFailureSurfacesError() async {
        let project = ProjectDto(projectId: "p1", name: "app", rootPath: "/src/app", isOpen: true, currentBranch: "main")
        let daemon = MockFeatureDaemonProxy {
            $0.listBoardsResult = .failure(.serverError("unimplemented"))
            $0.agentListSnapshot = AgentListSnapshotDto(
                agents: [
                    AgentDto(agentId: "a1", projectId: "p1", name: "lead", workingDirectory: "/tmp", program: "codex", status: .running, boardId: "brd-work"),
                ],
                frozenProjectIds: ["p1"]
            )
        }
        let viewModel = await makeViewModel(daemon: daemon)

        await viewModel.reload()

        #expect(viewModel.errorMessage != nil)
        #expect(viewModel.boardTabs.isEmpty)
        #expect(!viewModel.canCloseShownBoard)
        #expect(!viewModel.canStartAgent(in: project))
        #expect(viewModel.isProjectFrozen("p1"))
        #expect(viewModel.agents.map(\.agentId) == ["a1"])
    }

    @Test("開啟啟動新 Agent 表單前先重新載入，若原本顯示的 Board 已被其他端關閉則改用存活的 Board 而不偷偷重開")
    func prepareStartAgentViewModelReloadsBeforeChoosingBoard() async {
        let project = ProjectDto(projectId: "p1", name: "app", rootPath: "/src/app", isOpen: true, currentBranch: "main")
        let search = BoardDto(boardId: "brd-1", projectId: "p1", name: "search", createdAtUnixMilli: 100)
        let billing = BoardDto(boardId: "brd-2", projectId: "p1", name: "billing", createdAtUnixMilli: 200)

        let daemon = MockFeatureDaemonProxy {
            $0.listBoardsResult = .success([search, billing])
        }
        let viewModel = await makeViewModel(daemon: daemon)
        await viewModel.reload()
        viewModel.selectBoard(id: "brd-1")
        #expect(viewModel.shownBoardId == "brd-1")

        // Another client closes "search"; preparing the start sheet reloads and moves right to "billing".
        daemon.setListBoardsResult(.success([billing]))
        let startVM = await viewModel.prepareStartAgentViewModel(for: project)
        #expect(viewModel.shownBoardId == "brd-2")
        #expect(startVM.boardDisplayName == "billing")
        #expect(startVM.makeStartInput().board == "billing")

        // Another client closes "billing" too; no Board is left, so the sheet cannot be submitted.
        daemon.setListBoardsResult(.success([]))
        let fallbackStartVM = await viewModel.prepareStartAgentViewModel(for: project)
        #expect(viewModel.shownBoardId == nil)
        #expect(!viewModel.canStartAgent(in: project))
        #expect(fallbackStartVM.makeStartInput().board == "")
        #expect(!fallbackStartVM.canSubmit)
    }
}
