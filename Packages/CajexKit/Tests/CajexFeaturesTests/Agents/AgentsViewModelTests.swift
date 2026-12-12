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
}
