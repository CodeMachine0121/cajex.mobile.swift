import Foundation
import Testing
import CajexDomain

@Suite("BoardTabsDomain")
struct BoardTabsDomainTests {
    private func makeAgent(
        id: String = "ag-1",
        boardId: String = "",
        status: AgentStatusVo = .running,
        exitCode: Int32? = nil,
        exitReason: AgentExitReasonVo = .unspecified
    ) -> AgentDto {
        AgentDto(
            agentId: id,
            projectId: "p1",
            name: id,
            workingDirectory: "/repo",
            program: "codex",
            status: status,
            exitCode: exitCode,
            exitReason: exitReason,
            boardId: boardId
        )
    }

    @Test("Board 依開啟順序排列，排除已關閉的 Board，並預設顯示第一個")
    func ordersByOpenOrderExcludingClosed() {
        let boards = [
            BoardDto(boardId: "brd-2", projectId: "p1", name: "billing", createdAtUnixMilli: 200),
            BoardDto(boardId: "brd-closed", projectId: "p1", name: "old", createdAtUnixMilli: 50, closedAtUnixMilli: 900),
            BoardDto(boardId: "brd-1", projectId: "p1", name: "search", createdAtUnixMilli: 100),
        ]

        let domain = BoardTabsDomain(boards: boards)

        #expect(domain.boards.map(\.name) == ["search", "billing"])
        #expect(domain.shownBoardId == "brd-1")
        #expect(domain.canCloseShownBoard)
        #expect(domain.startAgentBoardName == "search")
    }

    @Test("未帶時間戳記時，Board 維持傳入順序")
    func preservesInputOrderWhenTimestampsAbsent() {
        let boards = [
            BoardDto(boardId: "brd-a", projectId: "p1", name: "alpha"),
            BoardDto(boardId: "brd-b", projectId: "p1", name: "beta"),
        ]

        let domain = BoardTabsDomain(boards: boards)

        #expect(domain.boards.map(\.name) == ["alpha", "beta"])
    }

    @Test("專案沒有任何 Board 時，不顯示 Agent、不可關閉、也沒有可啟動 Agent 的 Board")
    func noBoardsShowsNothing() {
        let domain = BoardTabsDomain(boards: [])
        let agents = [makeAgent(id: "legacy", boardId: "")]

        #expect(domain.shownBoardId == nil)
        #expect(domain.agentsOnShownBoard(from: agents).isEmpty)
        #expect(!domain.canCloseShownBoard)
        #expect(domain.startAgentBoardName == "")
    }

    struct WarningScenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let status: AgentStatusVo
        let exitCode: Int32?
        let exitReason: AgentExitReasonVo
        let expectedWarning: Bool
    }

    static let warningScenarios: [WarningScenario] = [
        .init(testDescription: "已凍結應顯示警告", status: .frozen, exitCode: nil, exitReason: .unspecified, expectedWarning: true),
        .init(testDescription: "自行結束且 Exit Code 非 0 應顯示警告", status: .exited, exitCode: 1, exitReason: .processExited, expectedWarning: true),
        .init(testDescription: "啟動失敗應顯示警告", status: .exited, exitCode: nil, exitReason: .startFailed, expectedWarning: true),
        .init(testDescription: "因 Daemon 重啟中斷應顯示警告", status: .exited, exitCode: nil, exitReason: .interruptedByRestart, expectedWarning: true),
        .init(testDescription: "Exit Code 0 正常結束不顯示警告", status: .exited, exitCode: 0, exitReason: .processExited, expectedWarning: false),
        .init(testDescription: "手動停止（即使非 0 Exit Code）不顯示警告", status: .exited, exitCode: 143, exitReason: .stopped, expectedWarning: false),
        .init(testDescription: "Daemon 正常停止結束不顯示警告", status: .exited, exitCode: 1, exitReason: .daemonStopped, expectedWarning: false),
        .init(testDescription: "執行中不顯示警告", status: .running, exitCode: nil, exitReason: .unspecified, expectedWarning: false),
        .init(testDescription: "排隊中不顯示警告", status: .queued, exitCode: nil, exitReason: .unspecified, expectedWarning: false),
    ]

    @Test("Board 警告狀態依 Agent 凍結或異常結束規則判定", arguments: warningScenarios)
    func tabWarningRules(scenario: WarningScenario) throws {
        let domain = BoardTabsDomain(boards: [
            BoardDto(boardId: "brd-1", projectId: "p1", name: "search"),
        ])
        let agent = makeAgent(
            id: "a1",
            boardId: "brd-1",
            status: scenario.status,
            exitCode: scenario.exitCode,
            exitReason: scenario.exitReason
        )

        let tabs = domain.tabs(for: [agent])
        let searchTab = try #require(tabs.first { $0.boardId == "brd-1" })

        #expect(searchTab.hasWarning == scenario.expectedWarning)
    }

    struct SummaryScenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let statuses: [AgentStatusVo]
        let expectedLiveCount: Int
        let expectedDone: Bool
        let expectedLabel: String
    }

    static let summaryScenarios: [SummaryScenario] = [
        .init(
            testDescription: "兩執行中、一排隊中、一已結束 -> 顯示活著數量 2，非完成",
            statuses: [.running, .running, .queued, .exited],
            expectedLiveCount: 2,
            expectedDone: false,
            expectedLabel: "search 2"
        ),
        .init(
            testDescription: "啟動中與已凍結都計入 live count",
            statuses: [.starting, .frozen, .queued],
            expectedLiveCount: 2,
            expectedDone: false,
            expectedLabel: "search 2"
        ),
        .init(
            testDescription: "全部已結束且至少有一個 Agent -> 標記 ✓",
            statuses: [.exited, .exited],
            expectedLiveCount: 0,
            expectedDone: true,
            expectedLabel: "search ✓"
        ),
        .init(
            testDescription: "沒有任何 Agent 的空 Board -> 顯示 0 且不標記 ✓",
            statuses: [],
            expectedLiveCount: 0,
            expectedDone: false,
            expectedLabel: "search 0"
        ),
        .init(
            testDescription: "一個已結束、一個排隊中 -> 不標記 ✓，活著數量 0",
            statuses: [.exited, .queued],
            expectedLiveCount: 0,
            expectedDone: false,
            expectedLabel: "search 0"
        ),
    ]

    @Test("Board 標籤正確計算 live count、完成 ✓ 與顯示文字", arguments: summaryScenarios)
    func tabSummaries(scenario: SummaryScenario) throws {
        let domain = BoardTabsDomain(boards: [
            BoardDto(boardId: "brd-1", projectId: "p1", name: "search"),
        ])
        let agents = scenario.statuses.enumerated().map { index, status in
            makeAgent(id: "a\(index)", boardId: "brd-1", status: status, exitCode: status == .exited ? 0 : nil, exitReason: status == .exited ? .processExited : .unspecified)
        }

        let tabs = domain.tabs(for: agents)
        let searchTab = try #require(tabs.first { $0.boardId == "brd-1" })

        #expect(searchTab.liveCount == scenario.expectedLiveCount)
        #expect(searchTab.isDone == scenario.expectedDone)
        #expect(searchTab.displayLabel == scenario.expectedLabel)
        #expect(domain.liveAgentCount(on: "brd-1", in: agents) == scenario.expectedLiveCount)
    }

    @Test("切換 Board 只顯示該 Board 的 Agent，且新啟動的 Agent 帶入該 Board 名稱；沒有 Board 的舊 Agent 不顯示")
    func selectingBoardFiltersAgentsAndSetsStartBoardName() {
        let search = BoardDto(boardId: "brd-1", projectId: "p1", name: "search")
        let billing = BoardDto(boardId: "brd-2", projectId: "p1", name: "billing")
        let agents = [
            makeAgent(id: "legacy", boardId: ""),
            makeAgent(id: "s1", boardId: "brd-1"),
            makeAgent(id: "s2", boardId: "brd-1"),
            makeAgent(id: "b1", boardId: "brd-2"),
        ]

        let onSearch = BoardTabsDomain(boards: [search, billing])
        #expect(onSearch.agentsOnShownBoard(from: agents).map(\.agentId) == ["s1", "s2"])
        #expect(onSearch.startAgentBoardName == "search")
        #expect(onSearch.canCloseShownBoard)

        let onBillingByAgent = onSearch.selectingBoard(for: agents[3])
        #expect(onBillingByAgent.shownBoardId == "brd-2")
        #expect(onBillingByAgent.agentsOnShownBoard(from: agents).map(\.agentId) == ["b1"])

        let ignoredLegacy = onBillingByAgent.selectingBoard(for: agents[0])
        #expect(ignoredLegacy.shownBoardId == "brd-2")
    }

    @Test("目前顯示的 Board 關閉後，依序退到右鄰，沒有右鄰再退到左鄰，全部關閉則不顯示任何 Board")
    func fallbackRightElseLeftWhenShownBoardDisappears() {
        let search = BoardDto(boardId: "brd-1", projectId: "p1", name: "search", createdAtUnixMilli: 100)
        let billing = BoardDto(boardId: "brd-2", projectId: "p1", name: "billing", createdAtUnixMilli: 200)
        let release = BoardDto(boardId: "brd-3", projectId: "p1", name: "release", createdAtUnixMilli: 300)

        let showingBilling = BoardTabsDomain(boards: [search, billing, release], shownBoardId: "brd-2")
        let afterBillingClosed = showingBilling.applying(boards: [search, release])
        #expect(afterBillingClosed.shownBoardId == "brd-3")

        let afterReleaseClosed = afterBillingClosed.applying(boards: [search])
        #expect(afterReleaseClosed.shownBoardId == "brd-1")

        let afterAllClosed = afterReleaseClosed.applying(boards: [])
        #expect(afterAllClosed.shownBoardId == nil)
    }

    @Test("開啟新 Board 後附加於尾端並立即切換顯示，沒有 Board 時也可開啟")
    func addingAndShowingAppendsAndSelectsNewBoard() {
        let search = BoardDto(boardId: "brd-1", projectId: "p1", name: "search", createdAtUnixMilli: 100)
        let release = BoardDto(boardId: "brd-9", projectId: "p1", name: "release", createdAtUnixMilli: 500)

        let updated = BoardTabsDomain(boards: [search]).addingAndShowing(release)
        #expect(updated.boards.map(\.name) == ["search", "release"])
        #expect(updated.shownBoardId == "brd-9")
        #expect(updated.startAgentBoardName == "release")

        let first = BoardTabsDomain(boards: []).addingAndShowing(release)
        #expect(first.boards.map(\.name) == ["release"])
        #expect(first.shownBoardId == "brd-9")
    }
}
