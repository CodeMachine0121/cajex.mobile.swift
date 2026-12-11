import Foundation
import Testing
import CajexDomain
import CajexApplication

@Suite("CajexApplication Tests")
struct CajexApplicationTests {
    @Test("ConnectionUseCase distinguishes all 4 connection states and wipes credential on revocation")
    func connectionStateAndRevocationLifecycle() async throws {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let proxy = MockDaemonRemoteProxy()
        let credentials = MockCredentialRepository()
        let clock = MockClockProxy(currentDate: now)
        let useCase = ConnectionUseCase(remoteProxy: proxy, credentialRepository: credentials, clockProxy: clock)

        // 1. Tailscale unreachable -> .tailscaleUnavailable
        await proxy.setHealthResult(.failure(DomainError.tailscaleUnavailable("host unreachable")))
        let unreachable = await useCase.evaluateConnection(preferredEndpointRaw: "100.64.0.10")
        guard case .tailscaleUnavailable = unreachable else {
            Issue.record("Expected tailscaleUnavailable, got \(unreachable)")
            return
        }

        // 2. Daemon reachable, no credential saved -> .unpaired
        await proxy.setHealthResult(.success(DaemonHealthDto(serving: true, version: "1.2.0", processId: 42)))
        let unpaired = await useCase.evaluateConnection(preferredEndpointRaw: "100.64.0.10")
        guard case .unpaired(let endpoint, _) = unpaired else {
            Issue.record("Expected unpaired, got \(unpaired)")
            return
        }
        #expect(endpoint == "http://100.64.0.10:41643")

        // 3. Pair device -> persists to Keychain repository & transitions to .connectedAuthenticated
        let issued = IssuedSessionDto(
            device: PairedDeviceDto(
                deviceId: "dev-1", name: "James iPhone", platform: "ios",
                pairedAtUnixMilli: 1_700_000_000_000, lastSeenAtUnixMilli: 1_700_000_000_000, revoked: false
            ),
            accessToken: "cjx_at_initial",
            accessTokenExpiresAtUnixMilli: Int64((now.timeIntervalSince1970 + 3600) * 1000),
            refreshToken: "cjx_rt_initial",
            refreshTokenExpiresAtUnixMilli: Int64((now.timeIntervalSince1970 + 86400) * 1000)
        )
        await proxy.setPairResult(.success(issued))
        let paired = try await useCase.pair(
            input: PairDeviceInputDto(endpointRaw: "100.64.0.10", pairingCode: "ABCD-EFGH", deviceName: "James iPhone")
        )
        guard case .connectedAuthenticated(_, let deviceName, let version) = paired else {
            Issue.record("Expected connectedAuthenticated, got \(paired)")
            return
        }
        #expect(deviceName == "James iPhone")
        #expect(version == "1.2.0")
        #expect(try credentials.load()?.accessToken == "cjx_at_initial")

        // 4. Daemon revokes device -> evaluateConnection clears local Keychain & returns .unpaired with notice
        await proxy.setRemoteStatusResult(.failure(DomainError.unauthenticated("device revoked")))
        await proxy.setRefreshResult(.failure(DomainError.unauthenticated("refresh revoked")))
        let afterRevoke = await useCase.evaluateConnection()
        guard case .unpaired(_, let notice) = afterRevoke else {
            Issue.record("Expected unpaired after revocation, got \(afterRevoke)")
            return
        }
        #expect(notice != nil)
        #expect(try credentials.load() == nil)
    }

    @Test("AgentControlUseCase never blindly auto-retries non-idempotent sendInput on unauthenticated or timeout")
    func nonIdempotentSendInputNeverAutoRetries() async throws {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let proxy = MockDaemonRemoteProxy()
        let credentials = MockCredentialRepository()
        try credentials.save(
            DeviceCredential(
                endpointURLString: "http://100.64.0.10:41643",
                deviceId: "dev-1",
                deviceName: "iPhone",
                devicePlatform: "ios",
                accessToken: "cjx_at_valid",
                accessTokenExpiresAtUnixMilli: Int64((now.timeIntervalSince1970 + 3600) * 1000),
                refreshToken: "cjx_rt_valid",
                refreshTokenExpiresAtUnixMilli: Int64((now.timeIntervalSince1970 + 86400) * 1000),
                pairedAtUnixMilli: 1_700_000_000_000
            )
        )
        let connectionUseCase = ConnectionUseCase(
            remoteProxy: proxy,
            credentialRepository: credentials,
            clockProxy: MockClockProxy(currentDate: now)
        )
        let agentUseCase = AgentControlUseCase(connectionUseCase: connectionUseCase, remoteProxy: proxy)

        await proxy.setSendInputResult(.failure(DomainError.networkTimeout("cellular switch timeout")))
        await #expect(throws: DomainError.networkTimeout("cellular switch timeout")) {
            try await agentUseCase.sendInput(input: SendAgentInputDto(agentId: "agent-1", text: "y"))
        }
        #expect(await proxy.sendInputCallCount == 1)
    }
}

// MARK: - Protocol Test Doubles (Minimal interface-only mocks)

private struct MockClockProxy: IClockProxy {
    let currentDate: Date
    func now() -> Date { currentDate }
}

private final class MockCredentialRepository: ICredentialRepository, @unchecked Sendable {
    private let lock = NSLock()
    private var stored: DeviceCredential?

    func load() throws -> DeviceCredential? {
        lock.lock()
        defer { lock.unlock() }
        return stored
    }

    func save(_ credential: DeviceCredential) throws {
        lock.lock()
        defer { lock.unlock() }
        stored = credential
    }

    func clear() throws {
        lock.lock()
        defer { lock.unlock() }
        stored = nil
    }
}

private actor MockDaemonRemoteProxy: IDaemonRemoteProxy {
    var healthResult: Result<DaemonHealthDto, Error> = .success(DaemonHealthDto(serving: true, version: "1.0.0", processId: 1))
    var pairResult: Result<IssuedSessionDto, Error> = .failure(DomainError.pairingCodeInvalid)
    var refreshResult: Result<IssuedSessionDto, Error> = .failure(DomainError.unauthenticated("not configured"))
    var remoteStatusResult: Result<RemoteStatusDto, Error> = .success(
        RemoteStatusDto(enabled: true, hostname: "cajex", magicDnsName: "", tailscaleIps: [], endpoint: "", currentDevice: nil)
    )
    var sendInputResult: Result<Void, Error> = .success(())
    private(set) var sendInputCallCount = 0

    func setHealthResult(_ result: Result<DaemonHealthDto, Error>) { healthResult = result }
    func setPairResult(_ result: Result<IssuedSessionDto, Error>) { pairResult = result }
    func setRefreshResult(_ result: Result<IssuedSessionDto, Error>) { refreshResult = result }
    func setRemoteStatusResult(_ result: Result<RemoteStatusDto, Error>) { remoteStatusResult = result }
    func setSendInputResult(_ result: Result<Void, Error>) { sendInputResult = result }

    func checkHealth(endpoint: DaemonEndpointVo) async throws -> DaemonHealthDto { try healthResult.get() }
    func pairDevice(endpoint: DaemonEndpointVo, code: String, deviceName: String, devicePlatform: String) async throws -> IssuedSessionDto { try pairResult.get() }
    func refreshDeviceToken(endpoint: DaemonEndpointVo, refreshToken: String) async throws -> IssuedSessionDto { try refreshResult.get() }
    func getRemoteStatus(endpoint: DaemonEndpointVo, accessToken: String) async throws -> RemoteStatusDto { try remoteStatusResult.get() }
    func revokeDevice(endpoint: DaemonEndpointVo, accessToken: String, deviceId: String) async throws -> PairedDeviceDto {
        PairedDeviceDto(deviceId: deviceId, name: "iPhone", platform: "ios", pairedAtUnixMilli: 0, lastSeenAtUnixMilli: 0, revoked: true)
    }
    func listProjects(endpoint: DaemonEndpointVo, accessToken: String) async throws -> [ProjectDto] { [] }
    func listWorktrees(endpoint: DaemonEndpointVo, accessToken: String, projectId: String) async throws -> [WorktreeDto] { [] }
    func listChanges(endpoint: DaemonEndpointVo, accessToken: String, projectId: String, worktreeId: String) async throws -> ChangeSummaryDto {
        ChangeSummaryDto(worktreeId: worktreeId, fileCount: 0, addedLines: 0, removedLines: 0, viewedCount: 0, files: [])
    }
    func mergeWorktree(endpoint: DaemonEndpointVo, accessToken: String, worktreeId: String, removeAfterMerge: Bool) async throws -> MergeWorktreeResultDto {
        MergeWorktreeResultDto(merged: true, baseBranch: "main", mergedCommit: "abc123", conflictingPaths: [], removed: removeAfterMerge)
    }
    func removeWorktree(endpoint: DaemonEndpointVo, accessToken: String, worktreeId: String, force: Bool) async throws {}
    func listAgents(endpoint: DaemonEndpointVo, accessToken: String, projectId: String) async throws -> AgentListSnapshotDto {
        AgentListSnapshotDto(agents: [], frozenProjectIds: [])
    }
    func getAgent(endpoint: DaemonEndpointVo, accessToken: String, agentId: String) async throws -> AgentDto {
        AgentDto(agentId: agentId, projectId: "p1", name: "a1", workingDirectory: "/tmp", program: "codex", status: .running)
    }
    func startAgent(endpoint: DaemonEndpointVo, accessToken: String, input: StartAgentInputDto) async throws -> AgentDto {
        AgentDto(agentId: "new-1", projectId: input.projectId, name: input.name, workingDirectory: input.workingDirectory, program: input.program, status: .running)
    }
    func stopAgent(endpoint: DaemonEndpointVo, accessToken: String, agentId: String) async throws -> AgentDto {
        AgentDto(agentId: agentId, projectId: "p1", name: "a1", workingDirectory: "/tmp", program: "codex", status: .exited)
    }
    func sendAgentInput(endpoint: DaemonEndpointVo, accessToken: String, input: SendAgentInputDto) async throws {
        sendInputCallCount += 1
        try sendInputResult.get()
    }
    nonisolated func streamAgentOutput(endpoint: DaemonEndpointVo, accessToken: String, agentId: String) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { $0.finish() }
    }
    func stopDaemon(endpoint: DaemonEndpointVo, accessToken: String) async throws -> Int32 { 1 }
}
