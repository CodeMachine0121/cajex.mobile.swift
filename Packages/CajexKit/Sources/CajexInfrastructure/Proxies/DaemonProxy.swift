import Foundation
import CajexDomain

/// Connect-RPC (JSON + Connect Server Streaming) proxy communicating with the Cajex Daemon.
///
/// Every request is routed through the embedded Tailscale node's loopback SOCKS session when the node is running.
/// When it is not (not logged in, failed, or TailscaleKit not linked) the proxy fails closed: the system network is
/// used only for endpoints that `DaemonTransportPolicyDomain` accepts (HTTPS), and any other request is refused with
/// `DomainError.insecureTransportRefused` before it is sent, so tokens, pairing codes and terminal I/O never leave
/// the phone in cleartext outside the tailnet.
public final class DaemonProxy: IDaemonProxy, Sendable {
    /// Builds a `URLSession` routed through the tailnet, or returns nil when no tailnet path is available.
    public typealias TailnetSessionFactory = @Sendable (
        _ requestTimeout: TimeInterval,
        _ resourceTimeout: TimeInterval
    ) async -> URLSession?

    private let systemNetworkSession: URLSession
    private let systemNetworkStreamSession: URLSession
    private let tailnetSession: TailnetSessionFactory
    private let envelopeCodec: ConnectEnvelopeCodec
    private let requestTimeout: TimeInterval
    private let streamRequestTimeout: TimeInterval = 300
    private let streamResourceTimeout: TimeInterval = 3600

    public convenience init(
        tailscaleNodeProxy: TailscaleNodeProxy?,
        session: URLSession? = nil,
        streamSession: URLSession? = nil,
        requestTimeout: TimeInterval = 15
    ) {
        self.init(
            tailnetSession: { requestTimeout, resourceTimeout in
                await tailscaleNodeProxy?.makeSession(requestTimeout: requestTimeout, resourceTimeout: resourceTimeout)
            },
            session: session,
            streamSession: streamSession,
            requestTimeout: requestTimeout
        )
    }

    /// - Parameters:
    ///   - tailnetSession: source of tailnet-routed sessions; every request asks it first.
    ///   - session / streamSession: system-network sessions, used only when the transport policy allows it.
    public init(
        tailnetSession: @escaping TailnetSessionFactory,
        session: URLSession? = nil,
        streamSession: URLSession? = nil,
        requestTimeout: TimeInterval = 15
    ) {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = requestTimeout
        config.timeoutIntervalForResource = requestTimeout * 2
        config.waitsForConnectivity = false
        self.systemNetworkSession = session ?? URLSession(configuration: config)

        let streamConfig = URLSessionConfiguration.ephemeral
        streamConfig.timeoutIntervalForRequest = 300
        streamConfig.timeoutIntervalForResource = 3600
        streamConfig.waitsForConnectivity = false
        self.systemNetworkStreamSession = streamSession ?? URLSession(configuration: streamConfig)

        self.tailnetSession = tailnetSession
        self.envelopeCodec = ConnectEnvelopeCodec()
        self.requestTimeout = requestTimeout
    }

    public func checkHealth(endpoint: DaemonEndpointVo) async throws -> DaemonHealthDto {
        let response: HealthCheckWire = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.health.v1.HealthService/Check",
            body: EmptyWire(),
            accessToken: nil
        )
        return DaemonHealthDto(
            serving: response.status == "SERVING_STATUS_SERVING",
            version: response.version ?? "unknown",
            processId: response.processId ?? 0
        )
    }

    public func pairDevice(
        endpoint: DaemonEndpointVo,
        code: String,
        deviceName: String,
        devicePlatform: String
    ) async throws -> IssuedSessionDto {
        let request = PairDeviceRequestWire(code: code, deviceName: deviceName, devicePlatform: devicePlatform)
        let response: IssuedSessionWire = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.remote.v1.RemoteService/PairDevice",
            body: request,
            accessToken: nil
        )
        return response.toDto()
    }

    public func refreshDeviceToken(endpoint: DaemonEndpointVo, refreshToken: String) async throws -> IssuedSessionDto {
        let response: IssuedSessionWire = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.remote.v1.RemoteService/RefreshDeviceToken",
            body: RefreshTokenRequestWire(refreshToken: refreshToken),
            accessToken: nil
        )
        return response.toDto()
    }

    public func getRemoteStatus(endpoint: DaemonEndpointVo, accessToken: String) async throws -> RemoteStatusDto {
        let response: RemoteStatusWire = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.remote.v1.RemoteService/GetRemoteStatus",
            body: EmptyWire(),
            accessToken: accessToken
        )
        return RemoteStatusDto(
            enabled: response.enabled ?? false,
            hostname: response.hostname ?? "",
            magicDnsName: response.magicDnsName ?? "",
            tailscaleIps: response.tailscaleIps ?? [],
            endpoint: response.endpoint ?? "",
            currentDevice: response.currentDevice?.toDto()
        )
    }

    public func revokeDevice(endpoint: DaemonEndpointVo, accessToken: String, deviceId: String) async throws -> PairedDeviceDto {
        let response: RevokeDeviceWire = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.remote.v1.RemoteService/RevokePairedDevice",
            body: RevokeDeviceRequestWire(deviceId: deviceId),
            accessToken: accessToken
        )
        guard let device = response.device else {
            throw DomainError.serverError("Daemon 未回傳已撤銷的裝置資訊")
        }
        return device.toDto()
    }

    public func listProjects(endpoint: DaemonEndpointVo, accessToken: String) async throws -> [ProjectDto] {
        let response: ListProjectsWire = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.project.v1.ProjectService/ListProjects",
            body: EmptyWire(),
            accessToken: accessToken
        )
        return (response.projects ?? []).map { $0.toDto() }
    }

    public func openProject(endpoint: DaemonEndpointVo, accessToken: String, projectId: String) async throws -> ProjectDto {
        let response: SingleProjectWire = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.project.v1.ProjectService/OpenProject",
            body: ProjectActionRequestWire(project: projectId),
            accessToken: accessToken
        )
        guard let project = response.project else {
            throw DomainError.notFound("找不到專案 \(projectId)")
        }
        return project.toDto()
    }

    public func closeProject(endpoint: DaemonEndpointVo, accessToken: String, projectId: String) async throws -> ProjectDto {
        let response: SingleProjectWire = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.project.v1.ProjectService/CloseProject",
            body: ProjectActionRequestWire(project: projectId),
            accessToken: accessToken
        )
        guard let project = response.project else {
            throw DomainError.notFound("找不到專案 \(projectId)")
        }
        return project.toDto()
    }

    public func listWorktrees(endpoint: DaemonEndpointVo, accessToken: String, projectId: String) async throws -> [WorktreeDto] {
        let response: ListWorktreesWire = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.worktree.v1.WorktreeService/ListWorktrees",
            body: ListWorktreesRequestWire(project: projectId),
            accessToken: accessToken
        )
        return (response.worktrees ?? []).map { $0.toDto() }
    }

    public func listChanges(
        endpoint: DaemonEndpointVo,
        accessToken: String,
        projectId: String,
        worktreeId: String
    ) async throws -> ChangeSummaryDto {
        let response: ListChangesWire = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.change.v1.ChangeService/ListChanges",
            body: ListChangesRequestWire(project: projectId, worktreeId: worktreeId, range: "CHANGE_RANGE_ALL"),
            accessToken: accessToken
        )
        return ChangeSummaryDto(
            worktreeId: worktreeId,
            fileCount: response.fileCount ?? Int32(response.files?.count ?? 0),
            addedLines: response.addedLines ?? 0,
            removedLines: response.removedLines ?? 0,
            viewedCount: response.viewedCount ?? 0,
            files: (response.files ?? []).map { $0.toDto() }
        )
    }

    public func getFileChange(
        endpoint: DaemonEndpointVo,
        accessToken: String,
        projectId: String,
        worktreeId: String,
        path: String,
        includeLarge: Bool
    ) async throws -> FileChangeDto {
        let response: GetFileChangeWire = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.change.v1.ChangeService/GetFileChange",
            body: GetFileChangeRequestWire(
                project: projectId,
                worktreeId: worktreeId,
                path: path,
                range: "CHANGE_RANGE_ALL",
                ignoreWhitespace: false,
                includeLarge: includeLarge
            ),
            accessToken: accessToken
        )
        return response.toDto(fallbackPath: path)
    }

    public func markViewed(
        endpoint: DaemonEndpointVo,
        accessToken: String,
        projectId: String,
        worktreeId: String,
        path: String
    ) async throws {
        let _: EmptyWire = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.change.v1.ChangeService/MarkViewed",
            body: FileViewedRequestWire(project: projectId, worktreeId: worktreeId, path: path),
            accessToken: accessToken
        )
    }

    public func unmarkViewed(
        endpoint: DaemonEndpointVo,
        accessToken: String,
        projectId: String,
        worktreeId: String,
        path: String
    ) async throws {
        let _: EmptyWire = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.change.v1.ChangeService/UnmarkViewed",
            body: FileViewedRequestWire(project: projectId, worktreeId: worktreeId, path: path),
            accessToken: accessToken
        )
    }

    public func listAgents(endpoint: DaemonEndpointVo, accessToken: String, projectId: String) async throws -> AgentListSnapshotDto {
        let response: ListAgentsWire = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.agent.v1.AgentService/ListAgents",
            body: ListAgentsRequestWire(projectId: projectId),
            accessToken: accessToken
        )
        return AgentListSnapshotDto(
            agents: (response.agents ?? []).map { $0.toDto() },
            frozenProjectIds: response.frozenProjectIds ?? []
        )
    }

    public func getAgent(endpoint: DaemonEndpointVo, accessToken: String, agentId: String) async throws -> AgentDto {
        let response: SingleAgentWire = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.agent.v1.AgentService/GetAgent",
            body: AgentIdRequestWire(agentId: agentId),
            accessToken: accessToken
        )
        guard let agent = response.agent else {
            throw DomainError.notFound("找不到 Agent \(agentId)")
        }
        return agent.toDto()
    }

    public func startAgent(endpoint: DaemonEndpointVo, accessToken: String, input: StartAgentInputDto) async throws -> AgentDto {
        let response: SingleAgentWire = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.agent.v1.AgentService/StartAgent",
            body: StartAgentRequestWire(
                projectId: input.projectId,
                name: input.name,
                workingDirectory: input.workingDirectory,
                command: input.program,
                permissionLevel: input.permissionLevel,
                board: input.board
            ),
            accessToken: accessToken
        )
        guard let agent = response.agent else {
            throw DomainError.serverError("啟動 Agent 後 Daemon 未回傳狀態")
        }
        return agent.toDto()
    }

    public func stopAgent(endpoint: DaemonEndpointVo, accessToken: String, agentId: String) async throws -> AgentDto {
        let response: SingleAgentWire = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.agent.v1.AgentService/StopAgent",
            body: AgentIdRequestWire(agentId: agentId),
            accessToken: accessToken
        )
        guard let agent = response.agent else {
            throw DomainError.notFound("找不到 Agent \(agentId)")
        }
        return agent.toDto()
    }

    public func sendAgentInput(endpoint: DaemonEndpointVo, accessToken: String, input: SendAgentInputDto) async throws {
        let base64Bytes = input.bytes.base64EncodedString()
        let _: EmptyWire = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.agent.v1.AgentService/SendInput",
            body: SendInputRequestWire(agentId: input.agentId, data: base64Bytes),
            accessToken: accessToken
        )
    }

    public func resizeAgent(endpoint: DaemonEndpointVo, accessToken: String, input: ResizeAgentInputDto) async throws {
        let _: EmptyWire = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.agent.v1.AgentService/ResizeAgent",
            body: ResizeAgentRequestWire(
                agentId: input.agentId,
                size: TerminalSizeWire(columns: input.size.columns, rows: input.size.rows)
            ),
            accessToken: accessToken
        )
    }

    public func streamAgentOutput(
        endpoint: DaemonEndpointVo,
        accessToken: String,
        agentId: String
    ) -> AsyncThrowingStream<Data, Error> {
        let codec = self.envelopeCodec

        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    var request = URLRequest(url: endpoint.procedureURL(path: "/cajex.agent.v1.AgentService/StreamOutput"))
                    request.httpMethod = "POST"
                    request.setValue("application/connect+json", forHTTPHeaderField: "Content-Type")
                    request.setValue("1", forHTTPHeaderField: "Connect-Protocol-Version")
                    request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")

                    let bodyJSON = try JSONEncoder().encode(AgentIdRequestWire(agentId: agentId))
                    request.httpBody = codec.encodeFrame(payload: bodyJSON)

                    let streamRoute = try await self.trustedSession(
                        for: endpoint,
                        requestTimeout: self.streamRequestTimeout,
                        resourceTimeout: self.streamResourceTimeout,
                        systemNetworkSession: self.systemNetworkStreamSession
                    )
                    let (bytes, response) = try await streamRoute.session.bytes(for: request)
                    guard let httpResponse = response as? HTTPURLResponse else {
                        throw DomainError.tailscaleUnavailable("未收到有效 HTTP 回應")
                    }
                    if httpResponse.statusCode == 401 {
                        throw DomainError.unauthenticated("串流授權已失效")
                    }
                    if httpResponse.statusCode >= 400 {
                        throw DomainError.serverError("串流連線失敗 (HTTP \(httpResponse.statusCode))")
                    }

                    var buffer = Data()
                    var requiredByteCount = 5
                    let decoder = JSONDecoder()

                    for try await byte in bytes {
                        buffer.append(byte)
                        guard buffer.count >= requiredByteCount else { continue }
                        try Task.checkCancellation()
                        let frames = codec.drainFrames(from: &buffer)
                        requiredByteCount = codec.requiredByteCount(for: buffer)
                        for frame in frames {
                            if (frame.flags & codec.endStreamFlag) != 0 {
                                // A malformed end-of-stream trailer carries no usable error; treat it as a normal end.
                                if let endStream = try? decoder.decode(ConnectEndStreamWire.self, from: frame.payload),
                                   let wireError = endStream.error
                                {
                                    throw mapConnectError(
                                        code: wireError.code ?? "",
                                        message: wireError.message ?? "stream ended with error",
                                        procedure: "/cajex.agent.v1.AgentService/StreamOutput"
                                    )
                                }
                                continuation.finish()
                                return
                            }

                            // Frames that are not output chunks (keep-alives, unknown messages) are skipped on purpose.
                            // PTY bytes are yielded untouched: the terminal emulator reassembles UTF-8 characters and
                            // escape sequences split across frames, so nothing is carried or re-chunked here.
                            if let chunk = try? decoder.decode(StreamOutputChunkWire.self, from: frame.payload),
                               let base64 = chunk.data,
                               let rawData = Data(base64Encoded: base64),
                               !rawData.isEmpty
                            {
                                continuation.yield(rawData)
                            }
                        }
                    }
                    continuation.finish()
                } catch let domainError as DomainError {
                    continuation.finish(throwing: domainError)
                } catch {
                    if error is CancellationError {
                        continuation.finish(throwing: error)
                    } else if let urlError = error as? URLError, urlError.code == .cancelled {
                        continuation.finish(throwing: CancellationError())
                    } else {
                        continuation.finish(throwing: mapTransportError(error, isTailnetRoute: false))
                    }
                }
            }

            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    public func freezeProjects(
        endpoint: DaemonEndpointVo,
        accessToken: String,
        projectId: String?,
        freezeAll: Bool
    ) async throws -> ProjectFreezeResultDto {
        let body = FreezeProjectsRequestWire(
            project: freezeAll ? nil : projectId,
            all: freezeAll ? true : nil
        )
        let response: FreezeProjectsWire = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.agent.v1.AgentService/FreezeProjects",
            body: body,
            accessToken: accessToken
        )
        return response.toDto()
    }

    public func thawProjects(
        endpoint: DaemonEndpointVo,
        accessToken: String,
        projectId: String?,
        thawAll: Bool
    ) async throws -> ProjectFreezeResultDto {
        let body = FreezeProjectsRequestWire(
            project: thawAll ? nil : projectId,
            all: thawAll ? true : nil
        )
        let response: FreezeProjectsWire = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.agent.v1.AgentService/ThawProjects",
            body: body,
            accessToken: accessToken
        )
        return response.toDto()
    }

    public func listBoards(
        endpoint: DaemonEndpointVo,
        accessToken: String,
        projectId: String,
        includeClosed: Bool
    ) async throws -> [BoardDto] {
        let response: ListBoardsWire = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.agent.v1.AgentService/ListBoards",
            body: ListBoardsRequestWire(projectId: projectId, includeClosed: includeClosed),
            accessToken: accessToken
        )
        return (response.boards ?? []).map { $0.toDto() }
    }

    public func openBoard(
        endpoint: DaemonEndpointVo,
        accessToken: String,
        projectId: String,
        name: String
    ) async throws -> BoardDto {
        let response: OpenBoardWire = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.agent.v1.AgentService/OpenBoard",
            body: OpenBoardRequestWire(projectId: projectId, name: name),
            accessToken: accessToken
        )
        guard let board = response.board else {
            throw DomainError.serverError("開啟 Board 後 Daemon 未回傳資料")
        }
        return board.toDto()
    }

    public func closeBoard(
        endpoint: DaemonEndpointVo,
        accessToken: String,
        projectId: String,
        boardId: String
    ) async throws -> CloseBoardResultDto {
        let response: CloseBoardWire = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.agent.v1.AgentService/CloseBoard",
            body: CloseBoardRequestWire(projectId: projectId, boardId: boardId),
            accessToken: accessToken
        )
        return response.toDto()
    }

    public func stopDaemon(endpoint: DaemonEndpointVo, accessToken: String) async throws -> Int32 {
        let response: StopDaemonWire = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.daemon.v1.DaemonService/StopDaemon",
            body: EmptyWire(),
            accessToken: accessToken
        )
        return response.processId ?? 0
    }

    // MARK: - Internal Connect-RPC Unary Transport

    private func unary<Req: Encodable, Res: Decodable>(
        endpoint: DaemonEndpointVo,
        procedure: String,
        body: Req,
        accessToken: String?
    ) async throws -> Res {
        var request = URLRequest(url: endpoint.procedureURL(path: procedure))
        request.httpMethod = "POST"
        request.timeoutInterval = requestTimeout
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("1", forHTTPHeaderField: "Connect-Protocol-Version")
        if let accessToken, !accessToken.isEmpty {
            request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONEncoder().encode(body)

        // Resolved before the transport `do` so a refusal surfaces as-is instead of being remapped.
        let route = try await trustedSession(
            for: endpoint,
            requestTimeout: requestTimeout,
            resourceTimeout: requestTimeout * 2,
            systemNetworkSession: systemNetworkSession
        )
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await route.session.data(for: request)
        } catch {
            if error is CancellationError {
                throw error
            }
            if let urlError = error as? URLError, urlError.code == .cancelled {
                throw CancellationError()
            }
            throw mapTransportError(error, isTailnetRoute: route.isTailnet)
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw DomainError.tailscaleUnavailable("未收到有效 HTTP 回應")
        }

        if httpResponse.statusCode >= 400 {
            // Non-Connect error bodies fall through to the HTTP status mapping below.
            if let connectError = try? JSONDecoder().decode(ConnectErrorWire.self, from: data) {
                throw mapConnectError(
                    code: connectError.code ?? "",
                    message: connectError.message ?? "HTTP \(httpResponse.statusCode)",
                    procedure: procedure
                )
            }
            if httpResponse.statusCode == 401 {
                throw DomainError.unauthenticated("未授權 (HTTP 401)")
            }
            if httpResponse.statusCode == 403 {
                throw DomainError.permissionDenied("權限不足 (HTTP 403)")
            }
            throw DomainError.serverError("HTTP \(httpResponse.statusCode)")
        }

        let payload = data.isEmpty ? Data("{}".utf8) : data
        do {
            return try JSONDecoder().decode(Res.self, from: payload)
        } catch {
            throw DomainError.serverError("無法解析 Daemon 回應：\(error.localizedDescription)")
        }
    }

    /// The tailnet session when one is available; otherwise the system-network session, but only if the transport
    /// policy accepts the endpoint. Never falls back silently: an unsafe request is refused before it is built into
    /// a network call.
    private func trustedSession(
        for endpoint: DaemonEndpointVo,
        requestTimeout: TimeInterval,
        resourceTimeout: TimeInterval,
        systemNetworkSession: URLSession
    ) async throws -> (session: URLSession, isTailnet: Bool) {
        if let tailnet = await tailnetSession(requestTimeout, resourceTimeout) {
            return (tailnet, true)
        }
        try DaemonTransportPolicyDomain(endpoint: endpoint).authorizeSystemNetworkRoute()
        return (systemNetworkSession, false)
    }

    private func mapConnectError(code: String, message: String, procedure: String = "") -> DomainError {
        switch code {
        case "unauthenticated":
            if message.localizedCaseInsensitiveContains("pairing code") {
                return .pairingCodeInvalid
            }
            return .unauthenticated(message)
        case "permission_denied":
            return .permissionDenied(message)
        case "not_found":
            return .notFound(message)
        case "already_exists":
            return .alreadyExists(message)
        case "failed_precondition":
            return .failedPrecondition(message)
        case "invalid_argument":
            if procedure.hasSuffix("/PairDevice") || message.localizedCaseInsensitiveContains("pairing") {
                return .invalidPairingPayload(message)
            }
            return .invalidArgument(message)
        case "deadline_exceeded":
            return .networkTimeout(message)
        case "unavailable":
            return .tailscaleUnavailable(message)
        default:
            return .serverError(message)
        }
    }

    /// - Parameter isTailnetRoute: the request went through the embedded node's loopback proxy. A tailnet session only
    ///   exists while the node reports running, so a refused, dropped or timed-out connection there points at the
    ///   node's local sockets (reclaimed by iOS during suspension) and is reported as `tailnetProxyUnreachable`, which
    ///   lets the caller rebuild the node. Live streams pass false: they are rebuilt by the resume flow instead.
    private func mapTransportError(_ error: Error, isTailnetRoute: Bool) -> DomainError {
        if let urlError = error as? URLError {
            if isTailnetRoute {
                switch urlError.code {
                case .cannotConnectToHost, .networkConnectionLost, .timedOut:
                    return .tailnetProxyUnreachable(urlError.localizedDescription)
                default:
                    break
                }
            }
            switch urlError.code {
            case .timedOut:
                return .networkTimeout(urlError.localizedDescription)
            case .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed, .notConnectedToInternet, .networkConnectionLost:
                return .tailscaleUnavailable(urlError.localizedDescription)
            default:
                return .tailscaleUnavailable(urlError.localizedDescription)
            }
        }
        return .tailscaleUnavailable(error.localizedDescription)
    }
}
