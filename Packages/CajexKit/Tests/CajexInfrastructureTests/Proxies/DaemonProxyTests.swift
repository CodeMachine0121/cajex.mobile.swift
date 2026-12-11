import Foundation
import Testing
import CajexDomain
import CajexInfrastructure

@Suite("DaemonProxy")
struct DaemonProxyTests {
    private struct Fixture {
        let host: String
        let endpoint: DaemonEndpointVo
        let proxy: DaemonProxy
    }

    private func makeFixture(stub: MockURLProtocol.Stub) throws -> Fixture {
        let host = "stub-\(UUID().uuidString.lowercased()).test"
        MockURLProtocol.register(host: host, stub: stub)
        let endpoint = try DaemonEndpointVo(rawInput: "http://\(host):41643")
        let session = MockURLProtocol.makeSession()
        return Fixture(
            host: host,
            endpoint: endpoint,
            proxy: DaemonProxy(session: session, streamSession: session)
        )
    }

    private func jsonStub(_ statusCode: Int, _ json: String) -> MockURLProtocol.Stub {
        .response(statusCode: statusCode, body: Data(json.utf8))
    }

    @Test("健康檢查：解析服務狀態、版本與行程編號")
    func checkHealth() async throws {
        let fixture = try makeFixture(stub: jsonStub(200, #"{"status":"SERVING_STATUS_SERVING","version":"1.4.0","processId":77}"#))

        let health = try await fixture.proxy.checkHealth(endpoint: fixture.endpoint)

        #expect(health == DaemonHealthDto(serving: true, version: "1.4.0", processId: 77))
        #expect(MockURLProtocol.recordedRequests(host: fixture.host).first?.path == "/cajex.health.v1.HealthService/Check")
    }

    @Test("配對：Int64 以字串傳回時仍可解析，並正規化為 DTO")
    func pairDeviceDecodesProtoInt64Strings() async throws {
        let body = #"""
        {"device":{"deviceId":"dev-9","name":"James iPhone","platform":"ios","pairedAtUnixMilli":"1700000000000","lastSeenAtUnixMilli":"1700000000000","revoked":false},
         "accessToken":"cjx_at","accessTokenExpiresAtUnixMilli":"1700003600000",
         "refreshToken":"cjx_rt","refreshTokenExpiresAtUnixMilli":"1700086400000"}
        """#
        let fixture = try makeFixture(stub: jsonStub(200, body))

        let session = try await fixture.proxy.pairDevice(
            endpoint: fixture.endpoint, code: "123-456", deviceName: "James iPhone", devicePlatform: "ios"
        )

        #expect(session.device.deviceId == "dev-9")
        #expect(session.accessToken == "cjx_at")
        #expect(session.accessTokenExpiresAtUnixMilli == 1_700_003_600_000)
        #expect(session.refreshTokenExpiresAtUnixMilli == 1_700_086_400_000)
    }

    @Test("授權請求帶上 Bearer Token，專案欄位正規化")
    func listProjectsSendsBearerToken() async throws {
        let fixture = try makeFixture(stub: jsonStub(200, #"{"projects":[{"projectId":"p1","name":"Cajex","rootPath":"/repo","open":true,"currentBranch":"main"}]}"#))

        let projects = try await fixture.proxy.listProjects(endpoint: fixture.endpoint, accessToken: "tok-1")

        #expect(projects == [ProjectDto(projectId: "p1", name: "Cajex", rootPath: "/repo", isOpen: true, currentBranch: "main")])
        #expect(MockURLProtocol.recordedRequests(host: fixture.host).first?.authorization == "Bearer tok-1")
    }

    struct ErrorScenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let stub: MockURLProtocol.Stub
        let expected: DomainError
    }

    static let errorScenarios: [ErrorScenario] = [
        .init(testDescription: "配對碼無效", stub: .response(statusCode: 401, body: Data(#"{"code":"unauthenticated","message":"invalid pairing code"}"#.utf8)), expected: .pairingCodeInvalid),
        .init(testDescription: "Token 失效", stub: .response(statusCode: 401, body: Data(#"{"code":"unauthenticated","message":"token expired"}"#.utf8)), expected: .unauthenticated("token expired")),
        .init(testDescription: "找不到資源", stub: .response(statusCode: 404, body: Data(#"{"code":"not_found","message":"no project"}"#.utf8)), expected: .notFound("no project")),
        .init(testDescription: "無 Connect 錯誤本文的 403", stub: .response(statusCode: 403, body: Data()), expected: .permissionDenied("權限不足 (HTTP 403)")),
        .init(testDescription: "伺服器錯誤", stub: .response(statusCode: 500, body: Data()), expected: .serverError("HTTP 500")),
        .init(testDescription: "傳輸逾時", stub: .transportError(.timedOut), expected: .networkTimeout(URLError(.timedOut).localizedDescription)),
        .init(testDescription: "無法連上主機", stub: .transportError(.cannotConnectToHost), expected: .tailscaleUnavailable(URLError(.cannotConnectToHost).localizedDescription)),
    ]

    @Test("底層錯誤一律包成領域錯誤", arguments: errorScenarios)
    func mapsErrors(scenario: ErrorScenario) async throws {
        let fixture = try makeFixture(stub: scenario.stub)

        await #expect(throws: scenario.expected) {
            _ = try await fixture.proxy.listProjects(endpoint: fixture.endpoint, accessToken: "tok")
        }
    }

    @Test("內嵌 Tailscale 無法提供連線時，改用直連 Session 仍可呼叫 Daemon")
    func fallsBackToDirectSession() async throws {
        let host = "stub-\(UUID().uuidString.lowercased()).test"
        MockURLProtocol.register(host: host, stub: jsonStub(200, #"{"status":"SERVING_STATUS_SERVING","version":"1.0.0","processId":1}"#))
        let node = TailscaleNodeProxy(
            stateDirectoryURL: FileManager.default.temporaryDirectory.appendingPathComponent("tailscale_state_\(UUID().uuidString)"),
            hostname: "cajex-ios"
        )
        let session = MockURLProtocol.makeSession()
        let proxy = DaemonProxy(tailscaleNodeProxy: node, session: session, streamSession: session)

        let health = try await proxy.checkHealth(endpoint: DaemonEndpointVo(rawInput: "http://\(host):41643"))

        #expect(health.serving)
    }

    @Test("串流輸出：解碼封包、移除終端機控制碼並在結束封包收尾")
    func streamsSanitizedOutput() async throws {
        let codec = ConnectEnvelopeCodec()
        let colored = Data("\u{1B}[31mhello\u{1B}[0m".utf8).base64EncodedString()
        let body = codec.encodeFrame(payload: Data(#"{"data":"\#(colored)"}"#.utf8))
            + codec.encodeFrame(payload: Data("{}".utf8), flags: codec.endStreamFlag)
        let fixture = try makeFixture(stub: .response(statusCode: 200, body: body))

        var chunks: [String] = []
        for try await chunk in fixture.proxy.streamAgentOutput(endpoint: fixture.endpoint, accessToken: "tok", agentId: "agent-1") {
            chunks.append(chunk)
        }

        #expect(chunks == ["hello"])
        #expect(MockURLProtocol.recordedRequests(host: fixture.host).first?.path == "/cajex.agent.v1.AgentService/StreamOutput")
    }
}
