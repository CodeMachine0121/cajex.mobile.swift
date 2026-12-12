import Foundation
import Testing
import CajexDomain
import CajexApplication
import CajexFeatures

@Suite("FileDiffViewModel")
@MainActor
struct FileDiffViewModelTests {
    private let baseNow = Date(timeIntervalSince1970: 1_700_000_000)
    private let project = ProjectDto(projectId: "p1", name: "Cajex", rootPath: "/repo", isOpen: true, currentBranch: "main")
    private let worktree = WorktreeDto(
        worktreeId: "wt-1",
        projectId: "p1",
        ownerName: "agent-1",
        branch: "feat/diff",
        baseBranch: "main",
        checkoutPath: "/repo/.worktrees/diff",
        repositoryPlace: "repo"
    )
    private let fileA = ChangedFileSummaryDto(path: "Sources/A.swift", kind: .modified, addedLines: 3, removedLines: 1)
    private let fileB = ChangedFileSummaryDto(path: "Sources/B.swift", kind: .added, addedLines: 10, removedLines: 0)

    private func makeViewModel(daemon: MockFeatureDaemonProxy) -> FileDiffViewModel {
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
        let workspaceUseCase = ProjectWorkspaceUseCase(
            connectionUseCase: connectionUseCase,
            daemonProxy: daemon
        )
        let connectionViewModel = ConnectionViewModel(
            connectionUseCase: connectionUseCase,
            workspaceUseCase: workspaceUseCase,
            tailscaleNodeUseCase: TailscaleNodeUseCase(tailscaleNodeProxy: MockFeatureTailscaleNodeProxy()),
            networkPathMonitor: MockFeatureNetworkPathMonitor()
        )
        return FileDiffViewModel(
            project: project,
            worktree: worktree,
            files: [fileA, fileB],
            initialIndex: 0,
            workspaceUseCase: workspaceUseCase,
            connectionViewModel: connectionViewModel,
            onViewedChanged: { _, _ in }
        )
    }

    @Test("切換檔案後，舊檔案延遲回傳的 Diff 不得覆寫目前檔案與清單內容，且切換本身不重複發 RPC")
    func staleDiffResponseDoesNotOverwriteCurrentFile() async {
        let (enteredAStream, enteredAContinuation) = AsyncStream<Void>.makeStream()
        let (releaseAStream, releaseAContinuation) = AsyncStream<Void>.makeStream()

        let diffA = FileChangeDto(
            file: ChangedFileSummaryDto(path: "Sources/A.swift", kind: .modified, addedLines: 3, removedLines: 1, isViewed: true),
            sections: [ChangedSectionDto(oldStart: 1, oldCount: 1, newStart: 1, newCount: 2, lines: [])]
        )
        let diffB = FileChangeDto(
            file: ChangedFileSummaryDto(path: "Sources/B.swift", kind: .added, addedLines: 10, removedLines: 0, isViewed: false),
            sections: [ChangedSectionDto(oldStart: 0, oldCount: 0, newStart: 1, newCount: 10, lines: [])]
        )

        let daemon = MockFeatureDaemonProxy {
            $0.fileChangeHandlers["Sources/A.swift"] = {
                enteredAContinuation.yield()
                for await _ in releaseAStream { break }
                return diffA
            }
            $0.fileChangeHandlers["Sources/B.swift"] = {
                diffB
            }
        }
        let viewModel = makeViewModel(daemon: daemon)

        // 啟動 fileA 的載入並等它進入 RPC
        let loadATask = Task { await viewModel.loadCurrentDiff() }
        for await _ in enteredAStream { break }

        // 使用者切換至下一個檔案：goToNext 只切索引並清空狀態，不自行觸發第二次 RPC
        viewModel.goToNext()
        #expect(viewModel.currentIndex == 1)
        #expect(viewModel.currentFile?.path == "Sources/B.swift")
        #expect(viewModel.fileChange == nil)
        #expect(daemon.recorded.requestedFileChangePaths == ["Sources/A.swift"])

        // 模擬 .task(id:) 為 fileB 載入 Diff
        await viewModel.loadCurrentDiff()
        #expect(viewModel.fileChange == diffB)

        // 放行過期的 fileA 回應
        releaseAContinuation.yield()
        releaseAContinuation.finish()
        await loadATask.value

        // fileB 狀態必須維持完好，不可被過期的 fileA 覆寫
        #expect(viewModel.currentIndex == 1)
        #expect(viewModel.fileChange == diffB)
        #expect(viewModel.files[0].path == "Sources/A.swift")
        #expect(viewModel.files[1] == diffB.file)
        #expect(viewModel.errorMessage == nil)
    }

    @Test("loadCurrentDiff 遭取消時（CancellationError），應靜默忽略且不顯示錯誤橫幅")
    func cancelledLoadDoesNotSetErrorMessage() async {
        let daemon = MockFeatureDaemonProxy {
            $0.defaultFileChangeResult = .failure(CancellationError())
        }
        let viewModel = makeViewModel(daemon: daemon)

        await viewModel.loadCurrentDiff()

        #expect(viewModel.errorMessage == nil)
        #expect(viewModel.fileChange == nil)
        #expect(!viewModel.isLoading)
    }

    struct FontSizeScenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let increases: Int
        let decreases: Int
        let expectedStep: Int
        let expectedCanIncrease: Bool
        let expectedCanDecrease: Bool
    }

    nonisolated static let fontSizeScenarios: [FontSizeScenario] = [
        .init(testDescription: "未調整時，字體級距為 0 且可放大也可縮小",
              increases: 0, decreases: 0, expectedStep: 0, expectedCanIncrease: true, expectedCanDecrease: true),
        .init(testDescription: "放大兩次，字體級距為 +2",
              increases: 2, decreases: 0, expectedStep: 2, expectedCanIncrease: true, expectedCanDecrease: true),
        .init(testDescription: "持續放大時，應停在上限 +8 且不可再放大",
              increases: 20, decreases: 0, expectedStep: 8, expectedCanIncrease: false, expectedCanDecrease: true),
        .init(testDescription: "持續縮小時，應停在下限 -3 且不可再縮小",
              increases: 0, decreases: 20, expectedStep: -3, expectedCanIncrease: true, expectedCanDecrease: false),
    ]

    @Test("調整 Diff 字體大小時，級距受上下限約束", arguments: fontSizeScenarios)
    func fontSizeStepIsClamped(scenario: FontSizeScenario) {
        let viewModel = makeViewModel(daemon: MockFeatureDaemonProxy())

        for _ in 0..<scenario.increases { viewModel.increaseFontSize() }
        for _ in 0..<scenario.decreases { viewModel.decreaseFontSize() }

        #expect(viewModel.fontSizeStep == scenario.expectedStep)
        #expect(viewModel.canIncreaseFontSize == scenario.expectedCanIncrease)
        #expect(viewModel.canDecreaseFontSize == scenario.expectedCanDecrease)

        viewModel.resetFontSize()
        #expect(viewModel.fontSizeStep == 0)
    }

    @Test("Diff 預設不換行，切換後改為自動換行，再切換回到不換行，且不發任何 RPC")
    func lineWrapToggles() {
        let daemon = MockFeatureDaemonProxy()
        let viewModel = makeViewModel(daemon: daemon)

        #expect(!viewModel.isLineWrapEnabled)
        viewModel.toggleLineWrap()
        #expect(viewModel.isLineWrapEnabled)
        viewModel.toggleLineWrap()
        #expect(!viewModel.isLineWrapEnabled)
        #expect(daemon.recorded.requestedFileChangePaths.isEmpty)
    }
}
