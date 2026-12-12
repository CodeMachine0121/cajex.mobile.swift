import Foundation
import Testing
import CajexDomain
import CajexApplication

@Suite("ConnectionUseCase")
struct ConnectionUseCaseTests {
    private let hostA = makeCredential(endpoint: "http://100.64.0.10:41643", deviceId: "dev-a", accessToken: "cjx_at_a")
    private let hostB = makeCredential(endpoint: "http://100.64.0.20:41643", deviceId: "dev-b", accessToken: "cjx_at_b")

    private func makeUseCase(
        daemon: MockDaemonProxy,
        repository: MockCredentialRepository,
        node: MockTailscaleNodeProxy = MockTailscaleNodeProxy(),
        clock: MockClockProxy = MockClockProxy(currentDate: fixtureNow)
    ) -> ConnectionUseCase {
        ConnectionUseCase(
            daemonProxy: daemon,
            credentialRepository: repository,
            clockProxy: clock,
            tailscaleNodeProxy: node
        )
    }

    // MARK: - 四種連線狀態

    @Test("內嵌 Tailscale 尚未就緒（需登入／啟動中）時，應回報 Tailscale 無法使用且不打 Daemon",
          arguments: [
              TailscaleNodeStatusVo.needsLogin(authURL: URL(fileURLWithPath: "/tailscale-login")),
              TailscaleNodeStatusVo.starting,
          ])
    func nodeNotReady(nodeStatus: TailscaleNodeStatusVo) async {
        let daemon = MockDaemonProxy()
        let useCase = makeUseCase(
            daemon: daemon,
            repository: MockCredentialRepository(stored: SavedConnections(credentials: [hostA])),
            node: MockTailscaleNodeProxy(status: nodeStatus)
        )

        let status = await useCase.evaluateConnection()

        guard case .tailscaleUnavailable = status else {
            Issue.record("預期 tailscaleUnavailable，實際為 \(status)")
            return
        }
        #expect(daemon.recorded.healthCallCount == 0)
    }

    @Test("Daemon 無法連線時，應為 Tailscale 網路未就緒／無法連上 Daemon")
    func daemonUnreachable() async {
        let daemon = MockDaemonProxy { $0.healthResult = .failure(.tailscaleUnavailable("host unreachable")) }
        let useCase = makeUseCase(daemon: daemon, repository: MockCredentialRepository())

        let status = await useCase.evaluateConnection(preferredEndpointRaw: "100.64.0.10")

        guard case .tailscaleUnavailable = status else {
            Issue.record("預期 tailscaleUnavailable，實際為 \(status)")
            return
        }
    }

    @Test("Daemon 可達但尚無連線時，應為未配對並帶出標準化位址")
    func unpairedWithoutCredential() async {
        let useCase = makeUseCase(daemon: MockDaemonProxy(), repository: MockCredentialRepository())

        let status = await useCase.evaluateConnection(preferredEndpointRaw: "100.64.0.10")

        #expect(status == .unpaired(endpoint: "http://100.64.0.10:41643", notice: nil))
    }

    @Test("完全沒有位址可用時，應為未配對且不打 Daemon")
    func unpairedWithoutAnyEndpoint() async {
        let daemon = MockDaemonProxy()
        let useCase = makeUseCase(daemon: daemon, repository: MockCredentialRepository())

        let status = await useCase.evaluateConnection()

        #expect(status == .unpaired(endpoint: "", notice: nil))
        #expect(daemon.recorded.healthCallCount == 0)
    }

    @Test("使用中連線憑證有效時，應為已連線並驗證成功")
    func connectedWithActiveCredential() async {
        let daemon = MockDaemonProxy()
        let repository = MockCredentialRepository(stored: SavedConnections(credentials: [hostA, hostB], activeConnectionId: hostB.toDomain().connectionId))
        let useCase = makeUseCase(daemon: daemon, repository: repository)

        let status = await useCase.evaluateConnection()

        #expect(status == .connectedAuthenticated(endpoint: "http://100.64.0.20:41643", deviceName: "iPhone", daemonVersion: "1.2.0"))
        #expect(daemon.recorded.remoteStatusAccessTokens == ["cjx_at_b"])
    }

    @Test("Daemon 回報憑證已撤銷時，只清除該連線並回到未配對")
    func revokedCredentialIsRemoved() async {
        let daemon = MockDaemonProxy { $0.remoteStatusResult = .failure(.unauthenticated("device revoked")) }
        let repository = MockCredentialRepository(stored: SavedConnections(credentials: [hostA, hostB], activeConnectionId: hostA.toDomain().connectionId))
        let useCase = makeUseCase(daemon: daemon, repository: repository)

        let status = await useCase.evaluateConnection()

        guard case .unpaired(_, let notice) = status else {
            Issue.record("預期 unpaired，實際為 \(status)")
            return
        }
        #expect(notice != nil)
        #expect(repository.savedHistory.last?.credentials == [hostB])
    }

    // MARK: - 配對

    @Test("以 6 位數配對碼配對成功後，存入 Keychain 並設為使用中")
    func pairStoresAndActivates() async throws {
        let daemon = MockDaemonProxy { $0.pairResult = .success(makeIssuedSession()) }
        let repository = MockCredentialRepository(stored: SavedConnections(credentials: [hostA], activeConnectionId: hostA.toDomain().connectionId))
        let useCase = makeUseCase(daemon: daemon, repository: repository)

        let status = try await useCase.pair(
            input: PairDeviceInputDto(endpointRaw: "100.64.0.30", pairingCode: "123456", deviceName: "James iPhone")
        )

        #expect(status == .connectedAuthenticated(endpoint: "http://100.64.0.30:41643", deviceName: "James iPhone", daemonVersion: "1.2.0"))
        #expect(daemon.recorded.pairedCodes == ["123-456"])
        let saved = try #require(repository.savedHistory.last)
        #expect(saved.credentials.count == 2)
        #expect(saved.credentials.last?.accessToken == "cjx_at_issued")
        #expect(saved.activeConnectionId == saved.credentials.last?.toDomain().connectionId)
    }

    @Test("QR 配對使用 QR 內的位址與配對碼")
    func pairFromQR() async throws {
        let daemon = MockDaemonProxy { $0.pairResult = .success(makeIssuedSession()) }
        let repository = MockCredentialRepository()
        let useCase = makeUseCase(daemon: daemon, repository: repository)

        _ = try await useCase.pair(
            qrURIString: "cajex://pair?endpoint=http%3A%2F%2F100.64.0.30%3A41643&code=654-321",
            deviceName: "James iPhone"
        )

        #expect(daemon.recorded.pairedCodes == ["654-321"])
        #expect(repository.savedHistory.last?.credentials.first?.endpointURLString == "http://100.64.0.30:41643")
    }

    @Test("掃描 QR 碼後只回傳待確認的主機，不呼叫 Daemon 也不寫入 Keychain")
    func previewDoesNotContactDaemon() throws {
        let daemon = MockDaemonProxy()
        let repository = MockCredentialRepository()
        let useCase = makeUseCase(daemon: daemon, repository: repository)

        let preview = try useCase.previewPairing(
            qrURIString: "cajex://pair?endpoint=http%3A%2F%2F100.64.0.30%3A41643&code=654-321"
        )

        #expect(preview == PairingPreviewDto(host: "100.64.0.30", endpoint: "http://100.64.0.30:41643"))
        #expect(daemon.recorded.healthCallCount == 0)
        #expect(daemon.recorded.pairedCodes.isEmpty)
        #expect(repository.savedHistory.isEmpty)
    }

    struct MaliciousPairingScenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let qrURI: String
    }

    static let maliciousPairings: [MaliciousPairingScenario] = [
        .init(testDescription: "公網網域", qrURI: "cajex://pair?endpoint=https%3A%2F%2Fevil.example.com&code=654-321"),
        .init(testDescription: "區網 IP", qrURI: "cajex://pair?endpoint=http%3A%2F%2F192.168.1.20%3A41643&code=654-321"),
        .init(testDescription: "帳號資訊偽裝", qrURI: "cajex://pair?endpoint=http%3A%2F%2F100.64.0.1%40evil.com&code=654-321"),
    ]

    @Test("QR 碼指向 tailnet 外的主機時，預覽與配對都失敗，且配對碼不會送出", arguments: maliciousPairings)
    func maliciousQRNeverReachesDaemon(scenario: MaliciousPairingScenario) async {
        let daemon = MockDaemonProxy { $0.pairResult = .success(makeIssuedSession()) }
        let repository = MockCredentialRepository()
        let useCase = makeUseCase(daemon: daemon, repository: repository)

        #expect(throws: DomainError.self) {
            _ = try useCase.previewPairing(qrURIString: scenario.qrURI)
        }
        await #expect(throws: DomainError.self) {
            _ = try await useCase.pair(qrURIString: scenario.qrURI, deviceName: "iPhone")
        }
        #expect(daemon.recorded.healthCallCount == 0)
        #expect(daemon.recorded.pairedCodes.isEmpty)
        #expect(repository.savedHistory.isEmpty)
    }

    @Test("早期存下的 tailnet 外連線：不連線、提示刪除後重新配對，且不刪除使用者資料")
    func legacySavedEndpointOutsideTailnet() async {
        let legacy = makeCredential(endpoint: "http://192.168.1.10:41643", deviceId: "dev-legacy")
        let daemon = MockDaemonProxy()
        let repository = MockCredentialRepository(stored: SavedConnections(credentials: [legacy]))
        let useCase = makeUseCase(daemon: daemon, repository: repository)

        let status = await useCase.evaluateConnection()

        guard case .tailscaleUnavailable(let reason) = status else {
            Issue.record("預期 tailscaleUnavailable，實際為 \(status)")
            return
        }
        #expect(reason.contains("重新掃描配對"))
        #expect(daemon.recorded.healthCallCount == 0)
        #expect(repository.savedHistory.isEmpty)
    }

    @Test("早期存下的 tailnet 外連線仍可刪除：不打該主機，只移除本機憑證")
    func deleteLegacySavedEndpointOutsideTailnet() async throws {
        let legacy = makeCredential(endpoint: "https://evil.example.com", deviceId: "dev-legacy")
        let daemon = MockDaemonProxy()
        let repository = MockCredentialRepository(stored: SavedConnections(credentials: [legacy, hostA]))
        let useCase = makeUseCase(daemon: daemon, repository: repository)

        let result = try await useCase.deleteConnection(connectionId: legacy.toDomain().connectionId)

        #expect(!result.isRemoteRevoked)
        #expect(daemon.recorded.revokedDeviceIds.isEmpty)
        #expect(repository.savedHistory.last?.credentials == [hostA])
    }

    @Test("配對碼格式錯誤時，不呼叫 Daemon 配對也不寫入 Keychain", arguments: ["12345", "abcdef", "1234567"])
    func pairRejectsInvalidCode(code: String) async {
        let daemon = MockDaemonProxy()
        let repository = MockCredentialRepository()
        let useCase = makeUseCase(daemon: daemon, repository: repository)

        await #expect(throws: DomainError.self) {
            try await useCase.pair(input: PairDeviceInputDto(endpointRaw: "100.64.0.30", pairingCode: code, deviceName: "iPhone"))
        }
        #expect(daemon.recorded.pairedCodes.isEmpty)
        #expect(repository.savedHistory.isEmpty)
    }

    @Test("Tailscale 尚未登入時，配對應直接失敗並提示登入")
    func pairRequiresTailscaleLogin() async throws {
        let daemon = MockDaemonProxy()
        let repository = MockCredentialRepository()
        let loginURL = try #require(URL(string: "https://login.tailscale.com/a/x"))
        let useCase = makeUseCase(daemon: daemon, repository: repository, node: MockTailscaleNodeProxy(status: .needsLogin(authURL: loginURL)))

        await #expect(throws: DomainError.self) {
            try await useCase.pair(input: PairDeviceInputDto(endpointRaw: "100.64.0.30", pairingCode: "123456", deviceName: "iPhone"))
        }
        #expect(daemon.recorded.pairedCodes.isEmpty)
        #expect(repository.savedHistory.isEmpty)
    }

    @Test("配對碼無效時，錯誤原樣回報且不寫入 Keychain")
    func pairCodeRejectedByDaemon() async {
        let daemon = MockDaemonProxy { $0.pairResult = .failure(.pairingCodeInvalid) }
        let repository = MockCredentialRepository()
        let useCase = makeUseCase(daemon: daemon, repository: repository)

        await #expect(throws: DomainError.pairingCodeInvalid) {
            try await useCase.pair(input: PairDeviceInputDto(endpointRaw: "100.64.0.30", pairingCode: "111111", deviceName: "iPhone"))
        }
        #expect(repository.savedHistory.isEmpty)
    }

    // MARK: - 切換與刪除

    @Test("切換連線後，使用中連線改為指定的主機")
    func activateConnection() async throws {
        let repository = MockCredentialRepository(stored: SavedConnections(credentials: [hostA, hostB], activeConnectionId: hostA.toDomain().connectionId))
        let useCase = makeUseCase(daemon: MockDaemonProxy(), repository: repository)

        try await useCase.activateConnection(connectionId: hostB.toDomain().connectionId)

        #expect(repository.savedHistory.last?.activeConnectionId == hostB.toDomain().connectionId)
    }

    @Test("切換不存在的連線時應失敗且不寫入")
    func activateUnknownConnection() async {
        let repository = MockCredentialRepository(stored: SavedConnections(credentials: [hostA]))
        let useCase = makeUseCase(daemon: MockDaemonProxy(), repository: repository)

        await #expect(throws: DomainError.self) {
            try await useCase.activateConnection(connectionId: "missing")
        }
        #expect(repository.savedHistory.isEmpty)
    }

    @Test("刪除連線時，通知 Daemon 撤銷此裝置並移除本機憑證")
    func deleteRevokesAndRemoves() async throws {
        let daemon = MockDaemonProxy()
        let repository = MockCredentialRepository(stored: SavedConnections(credentials: [hostA, hostB], activeConnectionId: hostA.toDomain().connectionId))
        let useCase = makeUseCase(daemon: daemon, repository: repository)

        let result = try await useCase.deleteConnection(connectionId: hostB.toDomain().connectionId)

        #expect(result.isRemoteRevoked)
        #expect(result.remoteFailureMessage == nil)
        #expect(daemon.recorded.revokedDeviceIds == ["dev-b"])
        #expect(repository.savedHistory.last?.credentials == [hostA])
    }

    @Test("主機端無法撤銷時，仍移除本機憑證並回報原因")
    func deleteWhenDaemonUnreachable() async throws {
        let daemon = MockDaemonProxy { $0.revokeResult = .failure(.tailscaleUnavailable("offline")) }
        let repository = MockCredentialRepository(stored: SavedConnections(credentials: [hostA], activeConnectionId: hostA.toDomain().connectionId))
        let useCase = makeUseCase(daemon: daemon, repository: repository)

        let result = try await useCase.deleteConnection(connectionId: hostA.toDomain().connectionId)

        #expect(!result.isRemoteRevoked)
        #expect(result.remoteFailureMessage != nil)
        #expect(repository.savedHistory.last?.credentials.isEmpty == true)
    }

    @Test("刪除不存在的連線時應失敗且不呼叫 Daemon")
    func deleteUnknownConnection() async {
        let daemon = MockDaemonProxy()
        let useCase = makeUseCase(daemon: daemon, repository: MockCredentialRepository(stored: SavedConnections(credentials: [hostA])))

        await #expect(throws: DomainError.self) {
            _ = try await useCase.deleteConnection(connectionId: "missing")
        }
        #expect(daemon.recorded.revokedDeviceIds.isEmpty)
    }

    // MARK: - 授權執行

    @Test("Access Token 即將過期時，先換發並把新 Token 存回 Keychain 再執行操作")
    func refreshesExpiringTokenBeforeUse() async throws {
        let expiring = makeCredential(accessToken: "cjx_at_old", accessTokenValidFor: 30, refreshToken: "cjx_rt_old")
        let daemon = MockDaemonProxy { $0.refreshResult = .success(makeIssuedSession(deviceId: "dev-1", accessToken: "cjx_at_rotated", refreshToken: "cjx_rt_rotated")) }
        let repository = MockCredentialRepository(stored: SavedConnections(credentials: [expiring]))
        let useCase = makeUseCase(daemon: daemon, repository: repository)

        let usedToken = try await useCase.executeAuthorized(isIdempotent: true) { _, token in token }

        #expect(usedToken == "cjx_at_rotated")
        #expect(daemon.recorded.refreshedTokens == ["cjx_rt_old"])
        #expect(repository.savedHistory.last?.credentials.first?.accessToken == "cjx_at_rotated")
    }

    @Test("非冪等操作遇到未授權時，只送一次、不自動重試，並清除該連線憑證")
    func nonIdempotentUnauthenticatedIsNotRetried() async {
        let repository = MockCredentialRepository(stored: SavedConnections(credentials: [hostA, hostB], activeConnectionId: hostA.toDomain().connectionId))
        let daemon = MockDaemonProxy()
        let useCase = makeUseCase(daemon: daemon, repository: repository)

        await #expect(throws: DomainError.unauthenticated("revoked")) {
            try await useCase.executeAuthorized(isIdempotent: false) { _, _ -> Int in
                throw DomainError.unauthenticated("revoked")
            }
        }
        #expect(daemon.recorded.refreshedTokens.isEmpty)
        #expect(repository.savedHistory.last?.credentials == [hostB])
    }

    @Test("尚未配對時，授權操作應回報未驗證")
    func authorizedWithoutConnection() async {
        let useCase = makeUseCase(daemon: MockDaemonProxy(), repository: MockCredentialRepository())

        await #expect(throws: DomainError.self) {
            try await useCase.executeAuthorized(isIdempotent: true) { _, token in token }
        }
    }

    @Test("清單 DTO 只含顯示資料並標示使用中連線")
    func savedConnectionsDto() async throws {
        let repository = MockCredentialRepository(stored: SavedConnections(
            credentials: [hostA, hostB],
            activeConnectionId: hostB.toDomain().connectionId,
            lastEndpointURLString: hostB.endpointURLString
        ))
        let useCase = makeUseCase(daemon: MockDaemonProxy(), repository: repository)

        let dto = try await useCase.savedConnections()

        #expect(dto.connections.map(\.isActive) == [false, true])
        #expect(dto.connections.map(\.host) == ["100.64.0.10", "100.64.0.20"])
        #expect(dto.lastEndpoint == "http://100.64.0.20:41643")
    }

    // MARK: - 多主機切換與手動中斷 vs 解除配對

    @Test("一鍵切換主機（selectServer）應更新使用中主機並立即對新主機驗證連線")
    func selectServerSwitchesAndConnects() async throws {
        let daemon = MockDaemonProxy()
        let repository = MockCredentialRepository(stored: SavedConnections(
            credentials: [hostA, hostB],
            activeConnectionId: hostA.toDomain().connectionId
        ))
        let useCase = makeUseCase(daemon: daemon, repository: repository)

        let status = try await useCase.selectServer(connectionId: hostB.toDomain().connectionId)

        #expect(status == .connectedAuthenticated(endpoint: "http://100.64.0.20:41643", deviceName: "iPhone", daemonVersion: "1.2.0"))
        #expect(repository.savedHistory.last?.activeConnectionId == hostB.toDomain().connectionId)
        #expect(daemon.recorded.healthEndpoints == ["http://100.64.0.20:41643"])
        #expect(daemon.recorded.remoteStatusAccessTokens == ["cjx_at_b"])
    }

    @Test("手動中斷連線（disconnect）應保留 Keychain 憑證、不撤銷裝置，並阻擋授權操作直到重連")
    func disconnectKeepsCredentialsAndBlocksUntilReconnect() async throws {
        let daemon = MockDaemonProxy()
        let repository = MockCredentialRepository(stored: SavedConnections(
            credentials: [hostA, hostB],
            activeConnectionId: hostA.toDomain().connectionId
        ))
        let useCase = makeUseCase(daemon: daemon, repository: repository)

        let disconnected = await useCase.disconnect()

        #expect(disconnected == .disconnected(endpoint: "http://100.64.0.10:41643", host: "100.64.0.10"))
        #expect(daemon.recorded.revokedDeviceIds.isEmpty)
        #expect(repository.savedHistory.isEmpty)

        // 背景恢復時應維持手動中斷狀態，不自動呼叫 Daemon
        let keptDisconnected = await useCase.evaluateConnection(respectManualDisconnect: true)
        #expect(keptDisconnected == .disconnected(endpoint: "http://100.64.0.10:41643", host: "100.64.0.10"))
        #expect(daemon.recorded.healthCallCount == 0)

        // 中斷狀態下執行授權操作會被攔截
        await #expect(throws: DomainError.self) {
            try await useCase.executeAuthorized(isIdempotent: true) { _, token in token }
        }

        // 點選重連（reconnect）後恢復已連線狀態並可執行操作
        let reconnected = await useCase.reconnect()
        #expect(reconnected == .connectedAuthenticated(endpoint: "http://100.64.0.10:41643", deviceName: "iPhone", daemonVersion: "1.2.0"))
        let token = try await useCase.executeAuthorized(isIdempotent: true) { _, accessToken in accessToken }
        #expect(token == "cjx_at_a")
    }

    @Test("手動中斷後一鍵切換至另一台主機（selectServer）應清除中斷狀態並連上新主機")
    func selectServerAfterDisconnectReconnectsToTarget() async throws {
        let daemon = MockDaemonProxy()
        let repository = MockCredentialRepository(stored: SavedConnections(
            credentials: [hostA, hostB],
            activeConnectionId: hostA.toDomain().connectionId
        ))
        let useCase = makeUseCase(daemon: daemon, repository: repository)

        _ = await useCase.disconnect()
        let status = try await useCase.selectServer(connectionId: hostB.toDomain().connectionId)

        #expect(status == .connectedAuthenticated(endpoint: "http://100.64.0.20:41643", deviceName: "iPhone", daemonVersion: "1.2.0"))
        #expect(daemon.recorded.remoteStatusAccessTokens == ["cjx_at_b"])
    }

    // MARK: - 並發競態保護（Actor Reentrancy）

    @Test("進行中的 evaluateConnection() 若在 await 期間發生 disconnect()，必須中止並保留手動中斷狀態")
    func staleEvaluateAbortedAfterDisconnect() async {
        let (enteredStream, enteredContinuation) = AsyncStream<Void>.makeStream()
        let (releaseStream, releaseContinuation) = AsyncStream<Void>.makeStream()

        let daemon = MockDaemonProxy {
            $0.onCheckHealth = { _ in
                enteredContinuation.yield()
                for await _ in releaseStream { break }
            }
        }
        let repository = MockCredentialRepository(stored: SavedConnections(
            credentials: [hostA],
            activeConnectionId: hostA.toDomain().connectionId
        ))
        let useCase = makeUseCase(daemon: daemon, repository: repository)

        let evaluateTask = Task { await useCase.evaluateConnection() }
        for await _ in enteredStream { break }

        let disconnected = await useCase.disconnect()
        #expect(disconnected == .disconnected(endpoint: hostA.endpointURLString, host: "100.64.0.10"))

        releaseContinuation.yield()
        releaseContinuation.finish()

        let staleResult = await evaluateTask.value
        #expect(staleResult == .disconnected(endpoint: hostA.endpointURLString, host: "100.64.0.10"))
        #expect(daemon.recorded.remoteStatusAccessTokens.isEmpty)
        #expect(repository.savedHistory.isEmpty)

        // 手動中斷狀態不可被過期請求覆寫
        let stillDisconnected = await useCase.evaluateConnection(respectManualDisconnect: true)
        #expect(stillDisconnected == .disconnected(endpoint: hostA.endpointURLString, host: "100.64.0.10"))
    }

    @Test("進行中的 evaluateConnection() 若在 await 期間發生 selectServer()，過期評估必須中止且不得打舊主機驗證")
    func staleEvaluateAbortedAfterSelectServer() async throws {
        let (enteredHostAStream, enteredHostAContinuation) = AsyncStream<Void>.makeStream()
        let (releaseHostAStream, releaseHostAContinuation) = AsyncStream<Void>.makeStream()

        let daemon = MockDaemonProxy {
            $0.onCheckHealth = { endpoint in
                if endpoint.baseURL.absoluteString == "http://100.64.0.10:41643" {
                    enteredHostAContinuation.yield()
                    for await _ in releaseHostAStream { break }
                }
            }
        }
        let repository = MockCredentialRepository(stored: SavedConnections(
            credentials: [hostA, hostB],
            activeConnectionId: hostA.toDomain().connectionId
        ))
        let useCase = makeUseCase(daemon: daemon, repository: repository)

        let staleEvaluateTask = Task { await useCase.evaluateConnection() }
        for await _ in enteredHostAStream { break }

        let switchedStatus = try await useCase.selectServer(connectionId: hostB.toDomain().connectionId)
        #expect(switchedStatus == .connectedAuthenticated(endpoint: "http://100.64.0.20:41643", deviceName: "iPhone", daemonVersion: "1.2.0"))

        releaseHostAContinuation.yield()
        releaseHostAContinuation.finish()

        let staleResult = await staleEvaluateTask.value
        #expect(staleResult == switchedStatus)
        #expect(daemon.recorded.remoteStatusAccessTokens == ["cjx_at_b"])
    }

    @Test("換發 Token 期間若該主機已被刪除，refreshCredential 不得將已刪除主機寫回 Keychain")
    func refreshCredentialDoesNotResurrectDeletedServer() async {
        let (enteredRefreshStream, enteredRefreshContinuation) = AsyncStream<Void>.makeStream()
        let (releaseRefreshStream, releaseRefreshContinuation) = AsyncStream<Void>.makeStream()

        let expiring = makeCredential(
            endpoint: "http://100.64.0.10:41643",
            deviceId: "dev-a",
            accessToken: "cjx_at_old",
            accessTokenValidFor: 30,
            refreshToken: "cjx_rt_old"
        )
        let daemon = MockDaemonProxy {
            $0.refreshResult = .success(makeIssuedSession(deviceId: "dev-a", accessToken: "cjx_at_rotated", refreshToken: "cjx_rt_rotated"))
            $0.onRefreshToken = { _ in
                enteredRefreshContinuation.yield()
                for await _ in releaseRefreshStream { break }
            }
        }
        let repository = MockCredentialRepository(stored: SavedConnections(credentials: [expiring]))
        let useCase = makeUseCase(daemon: daemon, repository: repository)

        let refreshTask = Task {
            try await useCase.executeAuthorized(isIdempotent: true) { _, token in token }
        }
        for await _ in enteredRefreshStream { break }

        // 模擬並發 deleteConnection 已將此連線自 Keychain 移除
        repository.setStored(SavedConnections(credentials: []))

        releaseRefreshContinuation.yield()
        releaseRefreshContinuation.finish()

        await #expect(throws: DomainError.unauthenticated("此連線已移除")) {
            _ = try await refreshTask.value
        }
        #expect(repository.savedHistory.isEmpty)
    }

    // MARK: - 前景恢復：重建內嵌 Tailscale 節點

    struct ForegroundScenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let secondsInBackground: TimeInterval
        let expectedNodeCalls: [String]
    }

    @Test("回到前景時，依背景停留時長決定是否先重建節點，再重新連線", arguments: [
        ForegroundScenario(testDescription: "螢幕關閉 5 分鐘：先重建節點再重連", secondsInBackground: 300, expectedNodeCalls: ["rebuild"]),
        ForegroundScenario(testDescription: "剛好 10 秒：先重建節點再重連", secondsInBackground: 10, expectedNodeCalls: ["rebuild"]),
        ForegroundScenario(testDescription: "快速切換 3 秒：沿用既有節點直接重連", secondsInBackground: 3, expectedNodeCalls: ["start"]),
    ])
    func foregroundResumeRebuildsNodeThenReconnects(scenario: ForegroundScenario) async {
        let daemon = MockDaemonProxy()
        let node = MockTailscaleNodeProxy()
        let clock = MockClockProxy(currentDate: fixtureNow)
        let useCase = makeUseCase(
            daemon: daemon,
            repository: MockCredentialRepository(stored: SavedConnections(credentials: [hostA])),
            node: node,
            clock: clock
        )
        _ = await useCase.evaluateConnection()

        await useCase.recordEnteredBackground()
        clock.set(now: fixtureNow.addingTimeInterval(scenario.secondsInBackground))
        let status = await useCase.resumeAfterBackground()

        #expect(status.isAuthenticated)
        #expect(Array(node.callLog.dropFirst()) == scenario.expectedNodeCalls)
        #expect(daemon.recorded.healthCallCount == 2)
    }

    @Test("使用者手動中斷時，回到前景不重建節點也不重連；之後手動重連才先重建節點")
    func foregroundResumeKeepsManualDisconnect() async {
        let daemon = MockDaemonProxy()
        let node = MockTailscaleNodeProxy()
        let clock = MockClockProxy(currentDate: fixtureNow)
        let useCase = makeUseCase(
            daemon: daemon,
            repository: MockCredentialRepository(stored: SavedConnections(credentials: [hostA])),
            node: node,
            clock: clock
        )
        _ = await useCase.evaluateConnection()
        _ = await useCase.disconnect()

        await useCase.recordEnteredBackground()
        clock.set(now: fixtureNow.addingTimeInterval(300))
        let resumed = await useCase.resumeAfterBackground()

        #expect(resumed == .disconnected(endpoint: "http://100.64.0.10:41643", host: "100.64.0.10"))
        #expect(node.rebuildCallCount == 0)
        #expect(daemon.recorded.healthCallCount == 1)

        let reconnected = await useCase.reconnect()

        #expect(reconnected.isAuthenticated)
        #expect(node.callLog == ["start", "rebuild"])
    }

    struct HealthRetryScenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let healthResults: [Result<DaemonHealthDto, DomainError>]
        let expectedAuthenticated: Bool
        let expectedHealthCalls: Int
        let expectedRebuilds: Int
    }

    @Test("連線檢查打不到本機 tailnet 代理時，重建節點一次並重試一次", arguments: [
        HealthRetryScenario(
            testDescription: "重建後恢復：連線成功",
            healthResults: [.failure(.tailnetProxyUnreachable("connection refused")), .success(DaemonHealthDto(serving: true, version: "1.2.0", processId: 42))],
            expectedAuthenticated: true, expectedHealthCalls: 2, expectedRebuilds: 1
        ),
        HealthRetryScenario(
            testDescription: "重建後仍失敗：只重試一次就回報無法連線",
            healthResults: [.failure(.tailnetProxyUnreachable("connection refused"))],
            expectedAuthenticated: false, expectedHealthCalls: 2, expectedRebuilds: 1
        ),
        HealthRetryScenario(
            testDescription: "其他網路錯誤：不重建節點也不重試",
            healthResults: [.failure(.tailscaleUnavailable("host unreachable"))],
            expectedAuthenticated: false, expectedHealthCalls: 1, expectedRebuilds: 0
        ),
    ])
    func healthCheckRebuildsNodeOnce(scenario: HealthRetryScenario) async {
        let daemon = MockDaemonProxy { $0.healthResults = scenario.healthResults }
        let node = MockTailscaleNodeProxy()
        let useCase = makeUseCase(
            daemon: daemon,
            repository: MockCredentialRepository(stored: SavedConnections(credentials: [hostA])),
            node: node
        )

        let status = await useCase.evaluateConnection()

        #expect(status.isAuthenticated == scenario.expectedAuthenticated)
        #expect(daemon.recorded.healthCallCount == scenario.expectedHealthCalls)
        #expect(node.rebuildCallCount == scenario.expectedRebuilds)
    }

    @Test("回前景剛重建節點後連線檢查仍打不到代理時，只重試一次、不再重建第二次")
    func foregroundRebuildCountsAsTheOnlyRebuild() async {
        let daemon = MockDaemonProxy()
        let node = MockTailscaleNodeProxy()
        let clock = MockClockProxy(currentDate: fixtureNow)
        let useCase = makeUseCase(
            daemon: daemon,
            repository: MockCredentialRepository(stored: SavedConnections(credentials: [hostA])),
            node: node,
            clock: clock
        )
        _ = await useCase.evaluateConnection()
        await useCase.recordEnteredBackground()
        clock.set(now: fixtureNow.addingTimeInterval(300))
        daemon.setHealthResults([.failure(.tailnetProxyUnreachable("connection refused"))])

        let status = await useCase.resumeAfterBackground()

        #expect(!status.isAuthenticated)
        #expect(node.rebuildCallCount == 1)
        #expect(daemon.recorded.healthCallCount == 3)
    }
}
