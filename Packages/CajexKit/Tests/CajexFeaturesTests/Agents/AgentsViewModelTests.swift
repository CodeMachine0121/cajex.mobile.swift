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
        #expect(viewModel.canStartAgent(in: scenario.project) == scenario.expected)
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
            AgentDto(agentId: "a\(index)", projectId: "p1", name: "a\(index)", workingDirectory: "/tmp", program: "codex", status: status)
        }
        let daemon = MockFeatureDaemonProxy {
            $0.agentListSnapshot = AgentListSnapshotDto(agents: agents, frozenProjectIds: [])
        }
        let viewModel = await makeViewModel(daemon: daemon)

        await viewModel.reload()

        #expect(viewModel.activeAgents(matching: scenario.filter).map(\.agentId) == scenario.expectedActiveIds)
        #expect(viewModel.endedAgents.map(\.agentId) == scenario.expectedEndedIds)
    }
}
