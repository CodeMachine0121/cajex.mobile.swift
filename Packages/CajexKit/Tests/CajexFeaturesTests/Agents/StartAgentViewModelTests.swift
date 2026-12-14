import Foundation
import Testing
import CajexDomain
import CajexApplication
import CajexFeatures

@Suite("StartAgentViewModel")
@MainActor
struct StartAgentViewModelTests {
    private let baseNow = Date(timeIntervalSince1970: 1_700_000_000)
    private let project = ProjectDto(
        projectId: "p1",
        name: "Cajex",
        rootPath: "/Users/james/workspace/Cajex",
        isOpen: true,
        currentBranch: "main"
    )

    private struct Harness {
        let daemon: MockFeatureDaemonProxy
        let agentsViewModel: AgentsViewModel
        let startViewModel: StartAgentViewModel
    }

    private func makeHarness(configureDaemon: (inout MockFeatureDaemonProxy.State) -> Void = { _ in }) async -> Harness {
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
        let daemon = MockFeatureDaemonProxy(configure: configureDaemon)
        let connectionUseCase = ConnectionUseCase(
            daemonProxy: daemon,
            credentialRepository: MockFeatureCredentialRepository(stored: SavedConnections(credentials: [credential])),
            clockProxy: MockFeatureClockProxy(currentDate: baseNow),
            tailscaleNodeProxy: MockFeatureTailscaleNodeProxy()
        )
        let workspaceUseCase = ProjectWorkspaceUseCase(
            connectionUseCase: connectionUseCase,
            daemonProxy: daemon
        )
        let agentUseCase = AgentControlUseCase(
            connectionUseCase: connectionUseCase,
            daemonProxy: daemon
        )
        let connectionViewModel = ConnectionViewModel(
            connectionUseCase: connectionUseCase,
            workspaceUseCase: workspaceUseCase,
            tailscaleNodeUseCase: TailscaleNodeUseCase(tailscaleNodeProxy: MockFeatureTailscaleNodeProxy()),
            networkPathMonitor: MockFeatureNetworkPathMonitor()
        )
        await connectionViewModel.reloadConnections()
        await connectionViewModel.refreshConnection(markReconnecting: false, reason: nil)
        let agentsViewModel = AgentsViewModel(
            agentUseCase: agentUseCase,
            connectionViewModel: connectionViewModel,
            scopedProjectId: project.projectId
        )
        await agentsViewModel.reload()
        let startViewModel = agentsViewModel.makeStartAgentViewModel(for: project)
        return Harness(daemon: daemon, agentsViewModel: agentsViewModel, startViewModel: startViewModel)
    }

    @Test("工作目錄留空或僅空白時，送出給 Daemon 的 workingDirectory 必須為專案根目錄", arguments: ["", "   ", "\t\n  "])
    func blankWorkingDirectoryFallsBackToProjectRootPath(rawDirectory: String) async {
        let harness = await makeHarness()
        harness.startViewModel.name = "  mobile-fixer  "
        harness.startViewModel.workingDirectory = rawDirectory

        let succeeded = await harness.startViewModel.submit()

        #expect(succeeded)
        #expect(harness.startViewModel.errorMessage == nil)
        #expect(harness.daemon.recorded.startedAgentInputs == [
            StartAgentInputDto(
                projectId: "p1",
                name: "mobile-fixer",
                workingDirectory: "/Users/james/workspace/Cajex",
                program: "claude-code",
                permissionLevel: "approve_edits",
                board: "work"
            )
        ])
        #expect(harness.agentsViewModel.agents.count == 1)
    }

    @Test("輸入自訂工作目錄時，送出 trim 後的自訂路徑而非專案根目錄")
    func customWorkingDirectoryIsPreservedAndTrimmed() async {
        let harness = await makeHarness()
        harness.startViewModel.workingDirectory = "  /Users/james/workspace/Cajex/.worktrees/feat  "

        let succeeded = await harness.startViewModel.submit()

        #expect(succeeded)
        #expect(harness.daemon.recorded.startedAgentInputs.first?.workingDirectory == "/Users/james/workspace/Cajex/.worktrees/feat")
    }

    @Test("切換 Program 時動態過濾權限清單，且不相容的權限等級會自動調整")
    func switchingProgramFiltersAndAutoAdjustsPermissionLevel() async {
        let harness = await makeHarness()
        let vm = harness.startViewModel

        // 預設為 claude-code + approve_edits，切換為 auto 合法
        vm.permissionLevel = .auto
        #expect(vm.permissionLevel == .auto)

        // 切換至 opencode：不支援 auto -> 自動退回預設
        vm.program = .opencode
        #expect(vm.supportedPermissionLevels == [.programDefault, .askEveryTime, .approveEdits, .approveEverything])
        #expect(vm.permissionLevel == .programDefault)

        // 選擇 opencode 支援的 ask_every_time，再切至 junie：junie 不支援 ask_every_time -> 自動退回預設
        vm.permissionLevel = .askEveryTime
        #expect(vm.permissionLevel == .askEveryTime)
        vm.program = .junie
        #expect(vm.supportedPermissionLevels == [.programDefault, .approveEdits, .approveEverything])
        #expect(vm.permissionLevel == .programDefault)

        // 切至 antigravity 選擇 auto，再切回 Daemon 預設 ("") -> 自動退回預設且只顯示安全交集
        vm.program = .antigravity
        vm.permissionLevel = .auto
        #expect(vm.permissionLevel == .auto)
        vm.program = .daemonDefault
        #expect(vm.supportedPermissionLevels == [.programDefault, .approveEdits, .approveEverything])
        #expect(vm.permissionLevel == .programDefault)

        // 送出時應傳入空字串 program 與空字串 permissionLevel（由 Daemon 選預設）
        let succeeded = await vm.submit()
        #expect(succeeded)
        #expect(harness.daemon.recorded.startedAgentInputs.first == StartAgentInputDto(
            projectId: "p1",
            name: "mobile-agent",
            workingDirectory: "/Users/james/workspace/Cajex",
            program: "",
            permissionLevel: "",
            board: "work"
        ))
    }

    @Test("Daemon 拒絕啟動時，回傳失敗並顯示錯誤訊息")
    func surfacesDaemonErrorOnFailure() async {
        let harness = await makeHarness {
            $0.startAgentResult = .failure(.invalidArgument("working directory does not exist"))
        }

        let succeeded = await harness.startViewModel.submit()

        #expect(!succeeded)
        #expect(harness.startViewModel.errorMessage?.contains("working directory does not exist") == true)
        #expect(harness.agentsViewModel.agents.isEmpty)
    }

    @Test("指定 Board 啟動時，送出的 StartAgentInputDto 帶入該 Board 名稱")
    func submitsSpecifiedBoardName() async {
        let daemon = MockFeatureDaemonProxy()
        var submittedInput: StartAgentInputDto?
        let startVM = StartAgentViewModel(project: project, board: "release") { input in
            submittedInput = input
            return nil
        }

        #expect(startVM.boardDisplayName == "release")
        let succeeded = await startVM.submit()

        #expect(succeeded)
        #expect(submittedInput?.board == "release")
        #expect(daemon.recorded.startedAgentInputs.isEmpty)
    }
}
