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
        let host = "stub-\(UUID().uuidString.lowercased()).ts.net"
        MockURLProtocol.register(host: host, stub: stub)
        let endpoint = try DaemonEndpointVo(rawInput: "http://\(host):41643")
        // The embedded node is running: every request goes through the tailnet session.
        let tailnet = MockURLProtocol.makeSession(route: "tailnet")
        return Fixture(
            host: host,
            endpoint: endpoint,
            proxy: DaemonProxy(tailnetSession: { _, _ in tailnet })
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
        .init(testDescription: "資源已存在", stub: .response(statusCode: 409, body: Data(#"{"code":"already_exists","message":"board name already taken"}"#.utf8)), expected: .alreadyExists("board name already taken")),
        .init(testDescription: "無效參數（非配對端點）", stub: .response(statusCode: 400, body: Data(#"{"code":"invalid_argument","message":"invalid project id"}"#.utf8)), expected: .invalidArgument("invalid project id")),
        .init(testDescription: "無 Connect 錯誤本文的 403", stub: .response(statusCode: 403, body: Data()), expected: .permissionDenied("權限不足 (HTTP 403)")),
        .init(testDescription: "伺服器錯誤", stub: .response(statusCode: 500, body: Data()), expected: .serverError("HTTP 500")),
        .init(testDescription: "經 tailnet 時沒有網路", stub: .transportError(.notConnectedToInternet), expected: .tailscaleUnavailable(URLError(.notConnectedToInternet).localizedDescription)),
    ]

    @Test("底層錯誤一律包成領域錯誤", arguments: errorScenarios)
    func mapsErrors(scenario: ErrorScenario) async throws {
        let fixture = try makeFixture(stub: scenario.stub)

        await #expect(throws: scenario.expected) {
            _ = try await fixture.proxy.listProjects(endpoint: fixture.endpoint, accessToken: "tok")
        }
    }

    @Test("配對端點的 invalid_argument 仍對應為 invalidPairingPayload")
    func mapsInvalidArgumentOnPairDeviceToInvalidPairingPayload() async throws {
        let fixture = try makeFixture(
            stub: jsonStub(400, #"{"code":"invalid_argument","message":"malformed code"}"#)
        )

        await #expect(throws: DomainError.invalidPairingPayload("malformed code")) {
            _ = try await fixture.proxy.pairDevice(
                endpoint: fixture.endpoint,
                code: "123-456",
                deviceName: "iPhone",
                devicePlatform: "ios"
            )
        }
    }

    @Test("Unary 請求遇 URLError(.cancelled) 時應拋出 CancellationError 而非 tailscaleUnavailable")
    func unaryCancelledPropagatesAsCancellationError() async throws {
        let fixture = try makeFixture(stub: .transportError(.cancelled))

        await #expect(throws: CancellationError.self) {
            _ = try await fixture.proxy.listProjects(endpoint: fixture.endpoint, accessToken: "tok")
        }
    }

    @Test("串流遇 URLError(.cancelled) 時應拋出 CancellationError 而非 tailscaleUnavailable")
    func streamCancelledPropagatesAsCancellationError() async throws {
        let fixture = try makeFixture(stub: .transportError(.cancelled))

        await #expect(throws: CancellationError.self) {
            for try await _ in fixture.proxy.streamAgentOutput(
                endpoint: fixture.endpoint,
                accessToken: "tok",
                agentId: "agent-1"
            ) {}
        }
    }

    // MARK: - Transport routing (fail closed)

    struct RoutingScenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let scheme: String
        let isTailnetAvailable: Bool
        /// nil means the request must be refused before reaching the network.
        let expectedRoute: String?
    }

    static let routingScenarios: [RoutingScenario] = [
        .init(testDescription: "節點執行中（http）：走 tailnet Session", scheme: "http", isTailnetAvailable: true, expectedRoute: "tailnet"),
        .init(testDescription: "節點執行中（https）：仍優先走 tailnet Session", scheme: "https", isTailnetAvailable: true, expectedRoute: "tailnet"),
        .init(testDescription: "節點未執行且為 http：拒絕送出，不碰網路", scheme: "http", isTailnetAvailable: false, expectedRoute: nil),
        .init(testDescription: "節點未執行但為 https：由 TLS 保護，可走系統網路", scheme: "https", isTailnetAvailable: false, expectedRoute: "system"),
    ]

    private func makeRoutingFixture(scenario: RoutingScenario, stub: MockURLProtocol.Stub) throws -> Fixture {
        let host = "stub-\(UUID().uuidString.lowercased()).ts.net"
        MockURLProtocol.register(host: host, stub: stub)
        let tailnet = MockURLProtocol.makeSession(route: "tailnet")
        let system = MockURLProtocol.makeSession(route: "system")
        let isTailnetAvailable = scenario.isTailnetAvailable
        let proxy = DaemonProxy(
            tailnetSession: { _, _ in isTailnetAvailable ? tailnet : nil },
            session: system,
            streamSession: system
        )
        return Fixture(
            host: host,
            endpoint: try DaemonEndpointVo(rawInput: "\(scenario.scheme)://\(host):41643"),
            proxy: proxy
        )
    }

    struct TransportErrorScenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let isTailnetAvailable: Bool
        let code: URLError.Code
        let expected: DomainError
    }

    static let transportErrorScenarios: [TransportErrorScenario] = [
        .init(testDescription: "經 tailnet 時本機代理拒絕連線：回報代理失效", isTailnetAvailable: true, code: .cannotConnectToHost,
              expected: .tailnetProxyUnreachable(URLError(.cannotConnectToHost).localizedDescription)),
        .init(testDescription: "經 tailnet 時連線中斷：回報代理失效", isTailnetAvailable: true, code: .networkConnectionLost,
              expected: .tailnetProxyUnreachable(URLError(.networkConnectionLost).localizedDescription)),
        .init(testDescription: "經 tailnet 時逾時（節點仍回報執行中）：回報代理失效", isTailnetAvailable: true, code: .timedOut,
              expected: .tailnetProxyUnreachable(URLError(.timedOut).localizedDescription)),
        .init(testDescription: "走系統網路（TLS）時無法連上主機：回報無法連線", isTailnetAvailable: false, code: .cannotConnectToHost,
              expected: .tailscaleUnavailable(URLError(.cannotConnectToHost).localizedDescription)),
        .init(testDescription: "走系統網路（TLS）時逾時：回報網路逾時", isTailnetAvailable: false, code: .timedOut,
              expected: .networkTimeout(URLError(.timedOut).localizedDescription)),
    ]

    @Test("傳輸錯誤依路由對應：只有經內嵌節點代理的失敗才視為本機代理失效", arguments: transportErrorScenarios)
    func mapsTransportErrorsByRoute(scenario: TransportErrorScenario) async throws {
        let fixture = try makeRoutingFixture(
            scenario: RoutingScenario(
                testDescription: scenario.testDescription,
                scheme: "https",
                isTailnetAvailable: scenario.isTailnetAvailable,
                expectedRoute: scenario.isTailnetAvailable ? "tailnet" : "system"
            ),
            stub: .transportError(scenario.code)
        )

        await #expect(throws: scenario.expected) {
            _ = try await fixture.proxy.listProjects(endpoint: fixture.endpoint, accessToken: "tok")
        }
    }

    @Test("Unary 請求（含 Token 與配對碼）：只走 tailnet 或 TLS，否則拒絕送出", arguments: routingScenarios)
    func unaryRouting(scenario: RoutingScenario) async throws {
        let body = #"{"device":{"deviceId":"d"},"accessToken":"at","refreshToken":"rt"}"#
        let fixture = try makeRoutingFixture(scenario: scenario, stub: jsonStub(200, body))

        let pair = {
            _ = try await fixture.proxy.pairDevice(
                endpoint: fixture.endpoint, code: "123-456", deviceName: "iPhone", devicePlatform: "ios"
            )
        }
        let refresh = {
            _ = try await fixture.proxy.refreshDeviceToken(endpoint: fixture.endpoint, refreshToken: "rt-secret")
        }
        let authorized = {
            _ = try await fixture.proxy.listProjects(endpoint: fixture.endpoint, accessToken: "at-secret")
        }

        if let expectedRoute = scenario.expectedRoute {
            try await pair()
            try await refresh()
            try await authorized()
            let routes = MockURLProtocol.recordedRequests(host: fixture.host).map(\.route)
            #expect(routes == [expectedRoute, expectedRoute, expectedRoute])
        } else {
            for operation in [pair, refresh, authorized] {
                await #expect {
                    try await operation()
                } throws: { error in
                    guard case DomainError.insecureTransportRefused = error else { return false }
                    return true
                }
            }
            #expect(MockURLProtocol.recordedRequests(host: fixture.host).isEmpty)
        }
    }

    @Test("終端機串流：只走 tailnet 或 TLS，否則拒絕連線", arguments: routingScenarios)
    func streamRouting(scenario: RoutingScenario) async throws {
        let codec = ConnectEnvelopeCodec()
        let body = codec.encodeFrame(payload: Data(#"{"data":"aGk="}"#.utf8))
            + codec.encodeFrame(payload: Data("{}".utf8), flags: codec.endStreamFlag)
        let fixture = try makeRoutingFixture(scenario: scenario, stub: .response(statusCode: 200, body: body))
        let stream = fixture.proxy.streamAgentOutput(endpoint: fixture.endpoint, accessToken: "at-secret", agentId: "agent-1")

        if let expectedRoute = scenario.expectedRoute {
            var received = Data()
            for try await chunk in stream {
                received.append(chunk)
            }
            #expect(received == Data("hi".utf8))
            #expect(MockURLProtocol.recordedRequests(host: fixture.host).map(\.route) == [expectedRoute])
        } else {
            await #expect {
                for try await _ in stream {}
            } throws: { error in
                guard case DomainError.insecureTransportRefused = error else { return false }
                return true
            }
            #expect(MockURLProtocol.recordedRequests(host: fixture.host).isEmpty)
        }
    }

    @Test("內嵌節點未連結 TailscaleKit 時（真實 TailscaleNodeProxy），http 請求一律拒絕")
    func realNodeWithoutTailnetRefusesCleartext() async throws {
        let host = "stub-\(UUID().uuidString.lowercased()).ts.net"
        MockURLProtocol.register(host: host, stub: jsonStub(200, #"{"status":"SERVING_STATUS_SERVING","version":"1.0.0","processId":1}"#))
        let node = TailscaleNodeProxy(
            stateDirectoryURL: FileManager.default.temporaryDirectory.appendingPathComponent("tailscale_state_\(UUID().uuidString)"),
            hostname: "cajex-ios"
        )
        let system = MockURLProtocol.makeSession(route: "system")
        let proxy = DaemonProxy(tailscaleNodeProxy: node, session: system, streamSession: system)

        await #expect {
            _ = try await proxy.checkHealth(endpoint: DaemonEndpointVo(rawInput: "http://\(host):41643"))
        } throws: { error in
            guard case DomainError.insecureTransportRefused = error else { return false }
            return true
        }
        #expect(MockURLProtocol.recordedRequests(host: host).isEmpty)
    }

    struct RawStreamScenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let raw: Data
        let splitOffsets: [Int]
    }

    static let rawStreamScenarios: [RawStreamScenario] = [
        .init(testDescription: "顏色與游標控制碼原封不動", raw: Data("\u{1B}[31mhello\u{1B}[0m\u{1B}[2J\u{1B}[H".utf8), splitOffsets: []),
        .init(testDescription: "UTF-8 字元被切在兩個封包之間", raw: Data("完成 ✅".utf8), splitOffsets: [1, 4]),
        .init(testDescription: "控制碼被切在兩個封包之間", raw: Data("a\u{1B}[38;5;208mb\u{1B}[?1049h".utf8), splitOffsets: [2, 6, 13]),
        .init(testDescription: "非 UTF-8 位元組也原樣保留", raw: Data([0x1B, 0x5B, 0x41, 0xFF, 0x00, 0x0D, 0x0A]), splitOffsets: [3]),
    ]

    @Test("串流輸出：每個封包的 PTY 位元組依序原樣送出，合併後與原始輸出完全相同", arguments: rawStreamScenarios)
    func streamsRawBytes(scenario: RawStreamScenario) async throws {
        let codec = ConnectEnvelopeCodec()
        let bounds = [0] + scenario.splitOffsets + [scenario.raw.count]
        let parts = zip(bounds, bounds.dropFirst()).map { scenario.raw.subdata(in: $0..<$1) }
        let body = parts.reduce(Data()) { body, part in
            body + codec.encodeFrame(payload: Data(#"{"data":"\#(part.base64EncodedString())"}"#.utf8))
        } + codec.encodeFrame(payload: Data("{}".utf8), flags: codec.endStreamFlag)
        let fixture = try makeFixture(stub: .response(statusCode: 200, body: body))

        var chunks: [Data] = []
        for try await chunk in fixture.proxy.streamAgentOutput(endpoint: fixture.endpoint, accessToken: "tok", agentId: "agent-1") {
            chunks.append(chunk)
        }

        #expect(chunks == parts)
        #expect(chunks.reduce(Data(), +) == scenario.raw)
        #expect(MockURLProtocol.recordedRequests(host: fixture.host).first?.path == "/cajex.agent.v1.AgentService/StreamOutput")
    }

    @Test("調整 PTY 尺寸：呼叫 ResizeAgent 並帶上欄數與列數")
    func resizeAgent() async throws {
        let fixture = try makeFixture(stub: jsonStub(200, "{}"))

        try await fixture.proxy.resizeAgent(
            endpoint: fixture.endpoint,
            accessToken: "tok",
            input: ResizeAgentInputDto(agentId: "agent-1", size: TerminalSizeVo(columns: 48, rows: 30))
        )

        let request = try #require(MockURLProtocol.recordedRequests(host: fixture.host).first)
        #expect(request.path == "/cajex.agent.v1.AgentService/ResizeAgent")
        #expect(request.authorization == "Bearer tok")
        let body = try #require(request.body)
        let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(json["agentId"] as? String == "agent-1")
        let size = try #require(json["size"] as? [String: Any])
        #expect(size["columns"] as? Int == 48)
        #expect(size["rows"] as? Int == 30)
    }

    @Test("送出輸入：原始位元組以 base64 傳給 SendInput，不加任何換行")
    func sendInputCarriesRawBytes() async throws {
        let fixture = try makeFixture(stub: jsonStub(200, "{}"))
        let bytes = Data([0x1B, 0x5B, 0x41, 0x03, 0x0D])

        try await fixture.proxy.sendAgentInput(
            endpoint: fixture.endpoint,
            accessToken: "tok",
            input: SendAgentInputDto(agentId: "agent-1", bytes: bytes)
        )

        let request = try #require(MockURLProtocol.recordedRequests(host: fixture.host).first)
        #expect(request.path == "/cajex.agent.v1.AgentService/SendInput")
        let body = try #require(request.body)
        let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(json["data"] as? String == bytes.base64EncodedString())
    }

    @Test("OpenProject 與 CloseProject：正確對應 Connect-RPC 路徑與專案 DTO")
    func openAndCloseProject() async throws {
        let openFixture = try makeFixture(
            stub: jsonStub(200, #"{"project":{"projectId":"p1","name":"Cajex","rootPath":"/repo","open":true,"currentBranch":"main"}}"#)
        )
        let opened = try await openFixture.proxy.openProject(endpoint: openFixture.endpoint, accessToken: "tok-open", projectId: "p1")
        #expect(opened == ProjectDto(projectId: "p1", name: "Cajex", rootPath: "/repo", isOpen: true, currentBranch: "main"))
        #expect(MockURLProtocol.recordedRequests(host: openFixture.host).first?.path == "/cajex.project.v1.ProjectService/OpenProject")
        #expect(MockURLProtocol.recordedRequests(host: openFixture.host).first?.authorization == "Bearer tok-open")

        let closeFixture = try makeFixture(
            stub: jsonStub(200, #"{"project":{"projectId":"p1","name":"Cajex","rootPath":"/repo","open":false,"currentBranch":"main"}}"#)
        )
        let closed = try await closeFixture.proxy.closeProject(endpoint: closeFixture.endpoint, accessToken: "tok-close", projectId: "p1")
        #expect(!closed.isOpen)
        #expect(MockURLProtocol.recordedRequests(host: closeFixture.host).first?.path == "/cajex.project.v1.ProjectService/CloseProject")
    }

    @Test("FreezeProjects 與 ThawProjects：正確解析專案 IDs 與受影響 Agent 數量")
    func freezeAndThawProjects() async throws {
        let freezeFixture = try makeFixture(stub: jsonStub(200, #"{"projectIds":["p1"],"agentCount":2}"#))
        let frozen = try await freezeFixture.proxy.freezeProjects(
            endpoint: freezeFixture.endpoint,
            accessToken: "tok",
            projectId: "p1",
            freezeAll: false
        )
        #expect(frozen == ProjectFreezeResultDto(projectIds: ["p1"], agentCount: 2))
        #expect(MockURLProtocol.recordedRequests(host: freezeFixture.host).first?.path == "/cajex.agent.v1.AgentService/FreezeProjects")

        let thawFixture = try makeFixture(stub: jsonStub(200, #"{"projectIds":["p1","p2"],"agentCount":4}"#))
        let thawed = try await thawFixture.proxy.thawProjects(
            endpoint: thawFixture.endpoint,
            accessToken: "tok",
            projectId: nil,
            thawAll: true
        )
        #expect(thawed == ProjectFreezeResultDto(projectIds: ["p1", "p2"], agentCount: 4))
        #expect(MockURLProtocol.recordedRequests(host: thawFixture.host).first?.path == "/cajex.agent.v1.AgentService/ThawProjects")
    }

    @Test("GetFileChange：正確解碼 Unified Diff Hunks 與行種類")
    func getFileChangeDecodesUnifiedDiff() async throws {
        let body = #"""
        {
          "file": {
            "path": "Sources/App.swift",
            "oldPath": "",
            "kind": "CHANGE_KIND_MODIFIED",
            "binary": false,
            "large": false,
            "addedLines": 2,
            "removedLines": 1,
            "viewed": true,
            "changedSinceViewed": false
          },
          "sections": [
            {
              "oldStart": 10,
              "oldCount": 2,
              "newStart": 10,
              "newCount": 3,
              "lines": [
                {"kind": "LINE_KIND_UNCHANGED", "oldNumber": 10, "newNumber": 10, "text": "struct App {"},
                {"kind": "LINE_KIND_REMOVED", "oldNumber": 11, "newNumber": 0, "text": "    let v = 1"},
                {"kind": "LINE_KIND_ADDED", "oldNumber": 0, "newNumber": 11, "text": "    let v = 2"},
                {"kind": "LINE_KIND_ADDED", "oldNumber": 0, "newNumber": 12, "text": "    let ready = true", "noFinalNewline": true}
              ]
            }
          ],
          "linesWithheld": false
        }
        """#
        let fixture = try makeFixture(stub: jsonStub(200, body))

        let change = try await fixture.proxy.getFileChange(
            endpoint: fixture.endpoint,
            accessToken: "tok",
            projectId: "p1",
            worktreeId: "wt-1",
            path: "Sources/App.swift",
            includeLarge: false
        )

        #expect(MockURLProtocol.recordedRequests(host: fixture.host).first?.path == "/cajex.change.v1.ChangeService/GetFileChange")
        #expect(change.file.path == "Sources/App.swift")
        #expect(change.file.kind == .modified)
        #expect(change.file.isViewed)
        #expect(!change.linesWithheld)
        #expect(change.sections.count == 1)
        #expect(change.sections[0].hunkHeader == "@@ -10,2 +10,3 @@")
        #expect(change.sections[0].lines.map(\.kind) == [.unchanged, .removed, .added, .added])
        #expect(change.sections[0].lines[3].noFinalNewline)
    }

    @Test("MarkViewed 與 UnmarkViewed：正確呼叫 ChangeService 端點")
    func markAndUnmarkViewed() async throws {
        let markFixture = try makeFixture(stub: jsonStub(200, "{}"))
        try await markFixture.proxy.markViewed(
            endpoint: markFixture.endpoint,
            accessToken: "tok",
            projectId: "p1",
            worktreeId: "wt-1",
            path: "Sources/App.swift"
        )
        #expect(MockURLProtocol.recordedRequests(host: markFixture.host).first?.path == "/cajex.change.v1.ChangeService/MarkViewed")

        let unmarkFixture = try makeFixture(stub: jsonStub(200, "{}"))
        try await unmarkFixture.proxy.unmarkViewed(
            endpoint: unmarkFixture.endpoint,
            accessToken: "tok",
            projectId: "p1",
            worktreeId: "wt-1",
            path: "Sources/App.swift"
        )
        #expect(MockURLProtocol.recordedRequests(host: unmarkFixture.host).first?.path == "/cajex.change.v1.ChangeService/UnmarkViewed")
    }

    @Test("ListBoards：呼叫 AgentService/ListBoards 並解析 Main 與開啟的 Boards")
    func listBoardsDecodesResponse() async throws {
        let body = #"""
        {
          "boards": [
            {"boardId": "", "projectId": "p1", "name": "Main", "createdAtUnixMilli": "0"},
            {"boardId": "brd-1", "projectId": "p1", "name": "search", "createdAtUnixMilli": "1700000001000"},
            {"boardId": "brd-2", "projectId": "p1", "name": "billing", "createdAtUnixMilli": "1700000002000", "closedAtUnixMilli": "1700000009000"}
          ]
        }
        """#
        let fixture = try makeFixture(stub: jsonStub(200, body))

        let boards = try await fixture.proxy.listBoards(
            endpoint: fixture.endpoint,
            accessToken: "tok",
            projectId: "p1",
            includeClosed: true
        )

        let request = try #require(MockURLProtocol.recordedRequests(host: fixture.host).first)
        #expect(request.path == "/cajex.agent.v1.AgentService/ListBoards")
        let requestBody = try #require(request.body.flatMap { String(data: $0, encoding: .utf8) })
        #expect(requestBody.contains(#""projectId":"p1""#))
        #expect(requestBody.contains(#""includeClosed":true"#))
        #expect(boards == [
            BoardDto(boardId: "", projectId: "p1", name: "Main", createdAtUnixMilli: 0, closedAtUnixMilli: 0),
            BoardDto(boardId: "brd-1", projectId: "p1", name: "search", createdAtUnixMilli: 1_700_000_001_000, closedAtUnixMilli: 0),
            BoardDto(boardId: "brd-2", projectId: "p1", name: "billing", createdAtUnixMilli: 1_700_000_002_000, closedAtUnixMilli: 1_700_000_009_000),
        ])
    }

    @Test("OpenBoard：呼叫 AgentService/OpenBoard 並回傳建立的 Board")
    func openBoardSendsNameAndDecodesBoard() async throws {
        let body = #"{"board":{"boardId":"brd-9","projectId":"p1","name":"release","createdAtUnixMilli":"1700000005000"}}"#
        let fixture = try makeFixture(stub: jsonStub(200, body))

        let board = try await fixture.proxy.openBoard(
            endpoint: fixture.endpoint,
            accessToken: "tok",
            projectId: "p1",
            name: "release"
        )

        let request = try #require(MockURLProtocol.recordedRequests(host: fixture.host).first)
        #expect(request.path == "/cajex.agent.v1.AgentService/OpenBoard")
        let requestBody = try #require(request.body.flatMap { String(data: $0, encoding: .utf8) })
        #expect(requestBody.contains(#""projectId":"p1""#))
        #expect(requestBody.contains(#""name":"release""#))
        #expect(board == BoardDto(boardId: "brd-9", projectId: "p1", name: "release", createdAtUnixMilli: 1_700_000_005_000))
    }

    @Test("CloseBoard：以 boardId 呼叫 AgentService/CloseBoard 並回傳停止的 Agent 清單")
    func closeBoardSendsBoardIdAndDecodesStoppedAgents() async throws {
        let fixture = try makeFixture(stub: jsonStub(200, #"{"stoppedAgentIds":["ag-1","ag-2"]}"#))

        let result = try await fixture.proxy.closeBoard(
            endpoint: fixture.endpoint,
            accessToken: "tok",
            projectId: "p1",
            boardId: "brd-9"
        )

        let request = try #require(MockURLProtocol.recordedRequests(host: fixture.host).first)
        #expect(request.path == "/cajex.agent.v1.AgentService/CloseBoard")
        let requestBody = try #require(request.body.flatMap { String(data: $0, encoding: .utf8) })
        #expect(requestBody.contains(#""projectId":"p1""#))
        #expect(requestBody.contains(#""boardId":"brd-9""#))
        #expect(!requestBody.contains(#""name""#))
        #expect(result == CloseBoardResultDto(stoppedAgentIds: ["ag-1", "ag-2"]))
    }

    @Test("ListAgents 與 StartAgent：解析 Agent 的 boardId/boardName/exitReason，並送出 StartAgent.board")
    func agentBoardFieldsAndStartAgentBoard() async throws {
        let listBody = #"""
        {
          "agents": [
            {
              "agentId": "ag-1",
              "projectId": "p1",
              "name": "lead",
              "workingDirectory": "/repo",
              "program": "codex",
              "status": "AGENT_STATUS_EXITED",
              "exitCode": 1,
              "exitReason": "EXIT_REASON_PROCESS_EXITED",
              "boardId": "brd-1",
              "boardName": "search"
            }
          ]
        }
        """#
        let listFixture = try makeFixture(stub: jsonStub(200, listBody))
        let snapshot = try await listFixture.proxy.listAgents(endpoint: listFixture.endpoint, accessToken: "tok", projectId: "p1")
        let agent = try #require(snapshot.agents.first)
        #expect(agent.boardId == "brd-1")
        #expect(agent.boardName == "search")
        #expect(agent.exitReason == .processExited)
        #expect(agent.exitCode == 1)

        let startBody = #"{"agent":{"agentId":"ag-2","projectId":"p1","name":"worker","workingDirectory":"/repo","program":"codex","status":"AGENT_STATUS_RUNNING","boardId":"brd-1","boardName":"search"}}"#
        let startFixture = try makeFixture(stub: jsonStub(200, startBody))
        let started = try await startFixture.proxy.startAgent(
            endpoint: startFixture.endpoint,
            accessToken: "tok",
            input: StartAgentInputDto(
                projectId: "p1",
                name: "worker",
                workingDirectory: "/repo",
                program: "codex",
                permissionLevel: "auto",
                board: "search"
            )
        )
        let startRequest = try #require(MockURLProtocol.recordedRequests(host: startFixture.host).first)
        let startRequestBody = try #require(startRequest.body.flatMap { String(data: $0, encoding: .utf8) })
        #expect(startRequestBody.contains(#""board":"search""#))
        #expect(started.boardId == "brd-1")
        #expect(started.boardName == "search")
    }
}
