import Foundation
import Testing
import CajexDomain
import CajexApplication
import CajexFeatures

@Suite("AgentDetailViewModel")
@MainActor
struct AgentDetailViewModelTests {
    private let baseNow = Date(timeIntervalSince1970: 1_700_000_000)

    private func makeViewModel(streamedChunks: [String]) async -> AgentDetailViewModel {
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
        let daemon = MockFeatureDaemonProxy { $0.streamedOutputChunks = streamedChunks }
        let connectionUseCase = ConnectionUseCase(
            daemonProxy: daemon,
            credentialRepository: MockFeatureCredentialRepository(stored: SavedConnections(credentials: [credential])),
            clockProxy: MockFeatureClockProxy(currentDate: baseNow),
            tailscaleNodeProxy: MockFeatureTailscaleNodeProxy()
        )
        let agentUseCase = AgentControlUseCase(connectionUseCase: connectionUseCase, daemonProxy: daemon)
        let connectionViewModel = ConnectionViewModel(
            connectionUseCase: connectionUseCase,
            workspaceUseCase: ProjectWorkspaceUseCase(connectionUseCase: connectionUseCase, daemonProxy: daemon),
            tailscaleNodeUseCase: TailscaleNodeUseCase(tailscaleNodeProxy: MockFeatureTailscaleNodeProxy()),
            networkPathMonitor: MockFeatureNetworkPathMonitor()
        )
        await connectionViewModel.reloadConnections()
        await connectionViewModel.refreshConnection(markReconnecting: false, reason: nil)
        let agentsViewModel = AgentsViewModel(
            agentUseCase: agentUseCase,
            connectionViewModel: connectionViewModel,
            scopedProjectId: "p1"
        )
        let agent = AgentDto(agentId: "a1", projectId: "p1", name: "a1", workingDirectory: "/tmp", program: "codex", status: .running)
        return agentsViewModel.makeDetailViewModel(for: agent)
    }

    private func waitUntilStreamEnds(_ viewModel: AgentDetailViewModel) async {
        for _ in 0..<200 where viewModel.isStreaming {
            try? await Task.sleep(for: .milliseconds(10)) // Polling only; a cancelled sleep simply ends the wait early.
        }
    }

    @Test("串流結束時，所有 chunk 依行切分並套用游標回捲後完整呈現")
    func streamedChunksBecomeLines() async throws {
        let viewModel = await makeViewModel(streamedChunks: [
            "building...\r", "\u{1B}[Kbuilt ✅\r\n",
            "第二", "行\n",
            "progress 10%\rprogress 100%\n",
        ])
        #expect(viewModel.outputLines.isEmpty)

        await viewModel.reconnectAndStream()
        await waitUntilStreamEnds(viewModel)

        #expect(viewModel.isStreaming == false)
        #expect(viewModel.outputLines.map(\.text) == ["built ✅", "第二行", "progress 100%"])
    }

    @Test("重新建立串流時，先前輸出會清空並以新串流內容為準")
    func reconnectClearsPreviousOutput() async throws {
        let viewModel = await makeViewModel(streamedChunks: ["only line\n"])

        await viewModel.reconnectAndStream()
        await waitUntilStreamEnds(viewModel)
        await viewModel.reconnectAndStream()
        await waitUntilStreamEnds(viewModel)

        #expect(viewModel.outputLines.map(\.text) == ["only line"])
    }
}
