import Foundation
import Testing
import CajexDomain
import CajexApplication
import CajexFeatures

@Suite("AgentDetailViewModel")
@MainActor
struct AgentDetailViewModelTests {
    private let baseNow = Date(timeIntervalSince1970: 1_700_000_000)

    private func makeViewModel(
        status: AgentStatusVo = .running,
        resizeDebounce: Duration = .milliseconds(40),
        configure: (inout MockFeatureDaemonProxy.State) -> Void = { _ in }
    ) async -> (AgentDetailViewModel, MockFeatureDaemonProxy) {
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
        let daemon = MockFeatureDaemonProxy {
            $0.agentStatus = status
            configure(&$0)
        }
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
        let agent = AgentDto(agentId: "a1", projectId: "p1", name: "a1", workingDirectory: "/tmp", program: "claude", status: status)
        let viewModel = AgentDetailViewModel(
            agent: agent,
            agentUseCase: AgentControlUseCase(connectionUseCase: connectionUseCase, daemonProxy: daemon),
            connectionViewModel: connectionViewModel,
            resizeDebounce: resizeDebounce
        )
        return (viewModel, daemon)
    }

    /// Polls until `condition` holds (or ~2 s pass); a cancelled sleep simply ends the wait early.
    private func waitUntil(_ condition: () -> Bool) async {
        for _ in 0..<200 where !condition() {
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    private func settle() async {
        try? await Task.sleep(for: .milliseconds(200)) // Lets debounce windows elapse; cancellation only shortens it.
    }

    // MARK: - Output

    @Test("PTY 位元組被切在任意位置時，仍逐塊原樣送到終端機畫面")
    func rawBytesPassThroughUnchanged() async {
        let chunks = [
            Data("\u{1B}[?1049h\u{1B}[3".utf8),
            Data("8;5;208m完".utf8.prefix(10)),
            Data("完".utf8.dropFirst(2)),
            Data("\u{1B}[0m\r\n".utf8),
        ]
        let (viewModel, _) = await makeViewModel { $0.streamedOutputChunks = chunks }
        var events: [TerminalOutputEventVo] = []
        viewModel.attachTerminal { events.append($0) }

        await viewModel.reconnectAndStream()
        await waitUntil { !viewModel.isStreaming }

        #expect(events == [.reset] + chunks.map { .output($0) })
    }

    @Test("重新建立串流時，先清空畫面再接收重播的輸出，畫面不會重複")
    func reconnectResetsBeforeReplay() async {
        let replay = [Data("line 1\r\n".utf8), Data("\u{1B}[32mline 2\u{1B}[0m".utf8)]
        let (viewModel, _) = await makeViewModel { $0.streamedOutputChunks = replay }
        var events: [TerminalOutputEventVo] = []
        viewModel.attachTerminal { events.append($0) }

        await viewModel.reconnectAndStream()
        await waitUntil { !viewModel.isStreaming }
        await viewModel.reconnectAndStream()
        await waitUntil { !viewModel.isStreaming }

        let once: [TerminalOutputEventVo] = [.reset] + replay.map { .output($0) }
        #expect(events == once + once)
    }

    @Test("畫面尚未接上前收到的輸出，接上時依序補送")
    func outputBeforeAttachIsDelivered() async {
        let chunks = [Data("early".utf8), Data(" output".utf8)]
        let (viewModel, _) = await makeViewModel { $0.streamedOutputChunks = chunks }

        await viewModel.reconnectAndStream()
        await waitUntil { !viewModel.isStreaming }
        var events: [TerminalOutputEventVo] = []
        viewModel.attachTerminal { events.append($0) }

        #expect(events == [.reset] + chunks.map { .output($0) })
    }

    // MARK: - Resize

    @Test("連續回報多個尺寸時，只在穩定後送出最後一個")
    func resizeIsDebounced() async {
        let (viewModel, daemon) = await makeViewModel()

        viewModel.terminalSizeChanged(TerminalSizeVo(columns: 40, rows: 20))
        viewModel.terminalSizeChanged(TerminalSizeVo(columns: 44, rows: 22))
        viewModel.terminalSizeChanged(TerminalSizeVo(columns: 48, rows: 30))
        await settle()

        #expect(daemon.recorded.resizeInputs == [ResizeAgentInputDto(agentId: "a1", size: TerminalSizeVo(columns: 48, rows: 30))])
    }

    @Test("尺寸沒變時不重送；尺寸改變才再送")
    func resizeSkipsDuplicates() async {
        let (viewModel, daemon) = await makeViewModel()
        let portrait = TerminalSizeVo(columns: 48, rows: 30)
        let landscape = TerminalSizeVo(columns: 100, rows: 14)

        viewModel.terminalSizeChanged(portrait)
        await settle()
        viewModel.terminalSizeChanged(portrait)
        await settle()
        viewModel.terminalSizeChanged(landscape)
        await settle()

        #expect(daemon.recorded.resizeInputs.map(\.size) == [portrait, landscape])
    }

    @Test("重新建立串流後，即使尺寸沒變也重新套用到 PTY（其他檢視者可能已改過）")
    func reconnectReappliesSize() async {
        let (viewModel, daemon) = await makeViewModel()
        let size = TerminalSizeVo(columns: 48, rows: 30)
        viewModel.terminalSizeChanged(size)
        await settle()

        await viewModel.reconnectAndStream()
        await settle()

        #expect(daemon.recorded.resizeInputs.map(\.size) == [size, size])
    }

    // MARK: - Input

    @Test("輔助列按鍵與黏滯 Ctrl 送出正確位元組")
    func accessoryKeysSendCorrectBytes() async {
        let (viewModel, daemon) = await makeViewModel()

        viewModel.press(.escape)
        viewModel.press(.tab)
        viewModel.press(.arrowUp)
        viewModel.press(.arrowLeft, applicationCursorKeys: true)
        viewModel.toggleControl()
        #expect(viewModel.isControlArmed)
        viewModel.sendTyped(Data("c".utf8))
        #expect(viewModel.isControlArmed == false)
        viewModel.type("|")
        await waitUntil { daemon.recorded.sentInputs.reduce(0) { $0 + $1.bytes.count } >= 10 }

        let sent = daemon.recorded.sentInputs.reduce(Data()) { $0 + $1.bytes }
        #expect(sent == Data([0x1B, 0x09, 0x1B, 0x5B, 0x41, 0x1B, 0x4F, 0x44, 0x03, 0x7C]))
        #expect(daemon.recorded.sentInputs.allSatisfy { $0.agentId == "a1" })
    }

    @Test("送出中持續打字時，後續按鍵依序合併成下一次送出")
    func keystrokesAreBatchedInOrder() async {
        let (viewModel, daemon) = await makeViewModel { $0.sendInputDelay = .milliseconds(100) }

        viewModel.sendTyped(Data("l".utf8))
        await waitUntil { daemon.recorded.sentInputs.count == 1 }
        viewModel.sendTyped(Data("s".utf8))
        viewModel.sendTyped(Data(" ".utf8))
        viewModel.sendTyped(Data("\r".utf8))
        await waitUntil { daemon.recorded.sentInputs.count == 2 }
        await settle()

        #expect(daemon.recorded.sentInputs.map(\.bytes) == [Data("l".utf8), Data("s \r".utf8)])
    }

    @Test("排隊中的 Agent 不接受任何輸入，也不調整 PTY 尺寸")
    func queuedAgentRejectsInput() async {
        let (viewModel, daemon) = await makeViewModel(status: .queued)

        #expect(viewModel.acceptsInput == false)
        viewModel.sendTyped(Data("hello\r".utf8))
        viewModel.press(.enter)
        viewModel.terminalSizeChanged(TerminalSizeVo(columns: 48, rows: 30))
        await settle()

        #expect(daemon.recorded.sentInputs.isEmpty)
        #expect(daemon.recorded.resizeInputs.isEmpty)
    }

    @Test("字體大小限制在可用範圍內")
    func fontSizeIsClamped() async {
        let (viewModel, _) = await makeViewModel()

        viewModel.setFontSize(100)
        #expect(viewModel.fontSize == viewModel.fontSizeRange.upperBound)
        viewModel.setFontSize(1)
        #expect(viewModel.fontSize == viewModel.fontSizeRange.lowerBound)
    }
}
