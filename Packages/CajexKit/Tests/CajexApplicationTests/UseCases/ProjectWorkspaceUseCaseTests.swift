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
}
