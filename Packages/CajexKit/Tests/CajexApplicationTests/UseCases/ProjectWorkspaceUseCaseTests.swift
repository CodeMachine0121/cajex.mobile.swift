import Foundation
import Testing
import CajexDomain
import CajexApplication

@Suite("ProjectWorkspaceUseCase")
struct ProjectWorkspaceUseCaseTests {
    private func makeUseCase(daemon: MockDaemonProxy, repository: MockCredentialRepository) -> ProjectWorkspaceUseCase {
        let connection = ConnectionUseCase(
            daemonProxy: daemon,
            credentialRepository: repository,
            clockProxy: MockClockProxy(currentDate: fixtureNow),
            tailscaleNodeProxy: MockTailscaleNodeProxy()
        )
        return ProjectWorkspaceUseCase(connectionUseCase: connection, daemonProxy: daemon)
    }

    @Test("冪等的專案查詢遇到未授權時，換發 Token 後自動重試一次")
    func listProjectsRetriesOnceAfterRefresh() async throws {
        let project = ProjectDto(projectId: "p1", name: "Cajex", rootPath: "/repo", isOpen: true, currentBranch: "main")
        let daemon = MockDaemonProxy {
            $0.listProjectsResults = [.failure(.unauthenticated("expired")), .success([project])]
            $0.refreshResult = .success(makeIssuedSession(deviceId: "dev-1", accessToken: "cjx_at_rotated", refreshToken: "cjx_rt_rotated"))
        }
        let repository = MockCredentialRepository(stored: SavedConnections(credentials: [makeCredential()]))
        let useCase = makeUseCase(daemon: daemon, repository: repository)

        let projects = try await useCase.listProjects()

        #expect(projects == [project])
        #expect(daemon.recorded.listProjectsAccessTokens == ["cjx_at_valid", "cjx_at_rotated"])
        #expect(daemon.recorded.refreshedTokens == ["cjx_rt_valid"])
    }

    @Test("停止 Daemon 逾時時，不會自動重送（非冪等）")
    func stopDaemonIsNeverAutoRetried() async {
        let daemon = MockDaemonProxy { $0.stopDaemonResult = .failure(.networkTimeout("timeout")) }
        let repository = MockCredentialRepository(stored: SavedConnections(credentials: [makeCredential()]))
        let useCase = makeUseCase(daemon: daemon, repository: repository)

        await #expect(throws: DomainError.networkTimeout("timeout")) {
            _ = try await useCase.stopDaemon()
        }
        #expect(daemon.recorded.stopDaemonAccessTokens == ["cjx_at_valid"])
    }

    @Test("開啟與關閉專案應透過授權呼叫傳遞專案識別碼")
    func openAndCloseProject() async throws {
        let daemon = MockDaemonProxy()
        let repository = MockCredentialRepository(stored: SavedConnections(credentials: [makeCredential()]))
        let useCase = makeUseCase(daemon: daemon, repository: repository)

        let opened = try await useCase.openProject(projectId: "proj-1")
        let closed = try await useCase.closeProject(projectId: "proj-1")

        #expect(opened.isOpen)
        #expect(!closed.isOpen)
        #expect(daemon.recorded.openedProjectIds == ["proj-1"])
        #expect(daemon.recorded.closedProjectIds == ["proj-1"])
    }

    @Test("取得單一檔案 Diff 與切換已閱狀態應正確轉送參數")
    func fileDiffAndViewedToggle() async throws {
        let diff = FileChangeDto(
            file: ChangedFileSummaryDto(path: "App.swift", kind: .modified, addedLines: 3, removedLines: 1, isViewed: false),
            sections: [
                ChangedSectionDto(
                    oldStart: 10,
                    oldCount: 2,
                    newStart: 10,
                    newCount: 4,
                    lines: [
                        DiffLineDto(kind: .added, oldNumber: 0, newNumber: 11, text: "let x = 1"),
                    ]
                ),
            ]
        )
        let daemon = MockDaemonProxy { $0.fileChangeResult = .success(diff) }
        let repository = MockCredentialRepository(stored: SavedConnections(credentials: [makeCredential()]))
        let useCase = makeUseCase(daemon: daemon, repository: repository)

        let loaded = try await useCase.loadFileChange(projectId: "proj-1", worktreeId: "wt-1", path: "App.swift", includeLarge: true)
        try await useCase.markFileViewed(projectId: "proj-1", worktreeId: "wt-1", path: "App.swift")
        try await useCase.unmarkFileViewed(projectId: "proj-1", worktreeId: "wt-1", path: "App.swift")

        #expect(loaded == diff)
        #expect(daemon.recorded.fileChangePaths == ["App.swift"])
        #expect(daemon.recorded.fileChangeIncludeLargeFlags == [true])
        #expect(daemon.recorded.markedViewedPaths == ["App.swift"])
        #expect(daemon.recorded.unmarkedViewedPaths == ["App.swift"])
    }
}
