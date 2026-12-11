import Foundation
import CajexDomain

/// Concrete Connect-RPC (JSON + Connect Server Streaming) proxy communicating with the Cajex Daemon over Tailscale.
public final class ConnectDaemonProxy: IDaemonRemoteProxy, Sendable {
    private let session: URLSession
    private let streamSession: URLSession
    private let envelopeCodec: ConnectEnvelopeCodec
    private let textSanitizer: TerminalTextSanitizer
    private let requestTimeout: TimeInterval

    public init(
        session: URLSession? = nil,
        streamSession: URLSession? = nil,
        requestTimeout: TimeInterval = 15
    ) {
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = requestTimeout
            config.timeoutIntervalForResource = requestTimeout * 2
            config.waitsForConnectivity = false
            self.session = URLSession(configuration: config)
        }

        if let streamSession {
            self.streamSession = streamSession
        } else {
            let streamConfig = URLSessionConfiguration.ephemeral
            streamConfig.timeoutIntervalForRequest = 300
            streamConfig.timeoutIntervalForResource = 3600
            streamConfig.waitsForConnectivity = false
            self.streamSession = URLSession(configuration: streamConfig)
        }

        self.envelopeCodec = ConnectEnvelopeCodec()
        self.textSanitizer = TerminalTextSanitizer()
        self.requestTimeout = requestTimeout
    }

    public func checkHealth(endpoint: DaemonEndpointVo) async throws -> DaemonHealthDto {
        let response: HealthCheckWireResponse = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.health.v1.HealthService/Check",
            body: EmptyWireBody(),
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
        let request = PairDeviceWireRequest(code: code, deviceName: deviceName, devicePlatform: devicePlatform)
        let response: IssuedSessionWireResponse = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.remote.v1.RemoteService/PairDevice",
            body: request,
            accessToken: nil
        )
        return response.toDto()
    }

    public func refreshDeviceToken(endpoint: DaemonEndpointVo, refreshToken: String) async throws -> IssuedSessionDto {
        let response: IssuedSessionWireResponse = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.remote.v1.RemoteService/RefreshDeviceToken",
            body: RefreshTokenWireRequest(refreshToken: refreshToken),
            accessToken: nil
        )
        return response.toDto()
    }

    public func getRemoteStatus(endpoint: DaemonEndpointVo, accessToken: String) async throws -> RemoteStatusDto {
        let response: RemoteStatusWireResponse = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.remote.v1.RemoteService/GetRemoteStatus",
            body: EmptyWireBody(),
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
        let response: RevokeDeviceWireResponse = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.remote.v1.RemoteService/RevokePairedDevice",
            body: RevokeDeviceWireRequest(deviceId: deviceId),
            accessToken: accessToken
        )
        guard let device = response.device else {
            throw DomainError.serverError("Daemon 未回傳已撤銷的裝置資訊")
        }
        return device.toDto()
    }

    public func listProjects(endpoint: DaemonEndpointVo, accessToken: String) async throws -> [ProjectDto] {
        let response: ListProjectsWireResponse = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.project.v1.ProjectService/ListProjects",
            body: EmptyWireBody(),
            accessToken: accessToken
        )
        return (response.projects ?? []).map { $0.toDto() }
    }

    public func listWorktrees(endpoint: DaemonEndpointVo, accessToken: String, projectId: String) async throws -> [WorktreeDto] {
        let response: ListWorktreesWireResponse = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.worktree.v1.WorktreeService/ListWorktrees",
            body: ListWorktreesWireRequest(project: projectId),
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
        let response: ListChangesWireResponse = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.change.v1.ChangeService/ListChanges",
            body: ListChangesWireRequest(project: projectId, worktreeId: worktreeId, range: "CHANGE_RANGE_ALL"),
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

    public func mergeWorktree(
        endpoint: DaemonEndpointVo,
        accessToken: String,
        worktreeId: String,
        removeAfterMerge: Bool
    ) async throws -> MergeWorktreeResultDto {
        let response: MergeWorktreeWireResponse = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.worktree.v1.WorktreeService/MergeWorktree",
            body: MergeWorktreeWireRequest(worktreeId: worktreeId, remove: removeAfterMerge),
            accessToken: accessToken
        )
        return MergeWorktreeResultDto(
            merged: response.outcome == "MERGE_OUTCOME_MERGED",
            baseBranch: response.baseBranch ?? "",
            mergedCommit: response.mergedCommit ?? "",
            conflictingPaths: response.conflictingPaths ?? [],
            removed: response.removed ?? false
        )
    }

    public func removeWorktree(
        endpoint: DaemonEndpointVo,
        accessToken: String,
        worktreeId: String,
        force: Bool
    ) async throws {
        let _: EmptyWireBody = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.worktree.v1.WorktreeService/RemoveWorktree",
            body: RemoveWorktreeWireRequest(worktreeId: worktreeId, force: force),
            accessToken: accessToken
        )
    }

    public func listAgents(endpoint: DaemonEndpointVo, accessToken: String, projectId: String) async throws -> AgentListSnapshotDto {
        let response: ListAgentsWireResponse = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.agent.v1.AgentService/ListAgents",
            body: ListAgentsWireRequest(projectId: projectId),
            accessToken: accessToken
        )
        return AgentListSnapshotDto(
            agents: (response.agents ?? []).map { $0.toDto() },
            frozenProjectIds: response.frozenProjectIds ?? []
        )
    }

    public func getAgent(endpoint: DaemonEndpointVo, accessToken: String, agentId: String) async throws -> AgentDto {
        let response: SingleAgentWireResponse = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.agent.v1.AgentService/GetAgent",
            body: AgentIdWireRequest(agentId: agentId),
            accessToken: accessToken
        )
        guard let agent = response.agent else {
            throw DomainError.notFound("找不到 Agent \(agentId)")
        }
        return agent.toDto()
    }

    public func startAgent(endpoint: DaemonEndpointVo, accessToken: String, input: StartAgentInputDto) async throws -> AgentDto {
        let response: SingleAgentWireResponse = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.agent.v1.AgentService/StartAgent",
            body: StartAgentWireRequest(
                projectId: input.projectId,
                name: input.name,
                workingDirectory: input.workingDirectory,
                command: input.program,
                permissionLevel: input.permissionLevel
            ),
            accessToken: accessToken
        )
        guard let agent = response.agent else {
            throw DomainError.serverError("啟動 Agent 後 Daemon 未回傳狀態")
        }
        return agent.toDto()
    }

    public func stopAgent(endpoint: DaemonEndpointVo, accessToken: String, agentId: String) async throws -> AgentDto {
        let response: SingleAgentWireResponse = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.agent.v1.AgentService/StopAgent",
            body: AgentIdWireRequest(agentId: agentId),
            accessToken: accessToken
        )
        guard let agent = response.agent else {
            throw DomainError.notFound("找不到 Agent \(agentId)")
        }
        return agent.toDto()
    }

    public func sendAgentInput(endpoint: DaemonEndpointVo, accessToken: String, input: SendAgentInputDto) async throws {
        let base64Bytes = input.encodedPayload().base64EncodedString()
        let _: EmptyWireBody = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.agent.v1.AgentService/SendInput",
            body: SendInputWireRequest(agentId: input.agentId, data: base64Bytes),
            accessToken: accessToken
        )
    }

    public func streamAgentOutput(
        endpoint: DaemonEndpointVo,
        accessToken: String,
        agentId: String
    ) -> AsyncThrowingStream<String, Error> {
        let streamSession = self.streamSession
        let codec = self.envelopeCodec
        let sanitizer = self.textSanitizer

        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    var request = URLRequest(url: endpoint.procedureURL(path: "/cajex.agent.v1.AgentService/StreamOutput"))
                    request.httpMethod = "POST"
                    request.setValue("application/connect+json", forHTTPHeaderField: "Content-Type")
                    request.setValue("1", forHTTPHeaderField: "Connect-Protocol-Version")
                    request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")

                    let bodyJSON = try JSONEncoder().encode(AgentIdWireRequest(agentId: agentId))
                    request.httpBody = codec.encodeFrame(payload: bodyJSON)

                    let (bytes, response) = try await streamSession.bytes(for: request)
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
                    let decoder = JSONDecoder()

                    for try await byte in bytes {
                        try Task.checkCancellation()
                        buffer.append(byte)
                        let frames = codec.drainFrames(from: &buffer)
                        for frame in frames {
                            if (frame.flags & ConnectEnvelopeCodec.endStreamFlag) != 0 {
                                if let endStream = try? decoder.decode(ConnectEndStreamWireResponse.self, from: frame.payload),
                                   let wireError = endStream.error
                                {
                                    throw mapConnectError(code: wireError.code ?? "", message: wireError.message ?? "stream ended with error")
                                }
                                continuation.finish()
                                return
                            }

                            if let chunk = try? decoder.decode(StreamOutputWireChunk.self, from: frame.payload),
                               let base64 = chunk.data,
                               let rawData = Data(base64Encoded: base64)
                            {
                                let decoded = String(decoding: rawData, as: UTF8.self)
                                let clean = sanitizer.sanitize(decoded)
                                if !clean.isEmpty {
                                    continuation.yield(clean)
                                }
                            }
                        }
                    }
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch let domainError as DomainError {
                    continuation.finish(throwing: domainError)
                } catch {
                    continuation.finish(throwing: mapTransportError(error))
                }
            }

            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    public func stopDaemon(endpoint: DaemonEndpointVo, accessToken: String) async throws -> Int32 {
        let response: StopDaemonWireResponse = try await unary(
            endpoint: endpoint,
            procedure: "/cajex.daemon.v1.DaemonService/StopDaemon",
            body: EmptyWireBody(),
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

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw mapTransportError(error)
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw DomainError.tailscaleUnavailable("未收到有效 HTTP 回應")
        }

        if httpResponse.statusCode >= 400 {
            if let connectError = try? JSONDecoder().decode(ConnectErrorWireBody.self, from: data) {
                throw mapConnectError(code: connectError.code ?? "", message: connectError.message ?? "HTTP \(httpResponse.statusCode)")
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

    private func mapConnectError(code: String, message: String) -> DomainError {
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
        case "failed_precondition":
            return .failedPrecondition(message)
        case "invalid_argument":
            return .invalidPairingPayload(message)
        case "deadline_exceeded":
            return .networkTimeout(message)
        case "unavailable":
            return .tailscaleUnavailable(message)
        default:
            return .serverError(message)
        }
    }

    private func mapTransportError(_ error: Error) -> DomainError {
        if let urlError = error as? URLError {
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

// MARK: - Wire Models (Private to Infrastructure; normalized to Domain DTOs before leaving this layer)

private struct ProtoInt64: Decodable {
    let value: Int64

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let intValue = try? container.decode(Int64.self) {
            self.value = intValue
        } else if let stringValue = try? container.decode(String.self), let parsed = Int64(stringValue) {
            self.value = parsed
        } else {
            self.value = 0
        }
    }
}

private struct EmptyWireBody: Codable {}

private struct ConnectErrorWireBody: Decodable {
    let code: String?
    let message: String?
}

private struct ConnectEndStreamWireResponse: Decodable {
    let error: ConnectErrorWireBody?
}

private struct HealthCheckWireResponse: Decodable {
    let status: String?
    let version: String?
    let processId: Int32?
}

private struct PairDeviceWireRequest: Encodable {
    let code: String
    let deviceName: String
    let devicePlatform: String
}

private struct RefreshTokenWireRequest: Encodable {
    let refreshToken: String
}

private struct PairedDeviceWireModel: Decodable {
    let deviceId: String?
    let name: String?
    let platform: String?
    let pairedAtUnixMilli: ProtoInt64?
    let lastSeenAtUnixMilli: ProtoInt64?
    let revoked: Bool?

    func toDto() -> PairedDeviceDto {
        PairedDeviceDto(
            deviceId: deviceId ?? "",
            name: name ?? "",
            platform: platform ?? "ios",
            pairedAtUnixMilli: pairedAtUnixMilli?.value ?? 0,
            lastSeenAtUnixMilli: lastSeenAtUnixMilli?.value ?? 0,
            revoked: revoked ?? false
        )
    }
}

private struct IssuedSessionWireResponse: Decodable {
    let device: PairedDeviceWireModel?
    let accessToken: String?
    let accessTokenExpiresAtUnixMilli: ProtoInt64?
    let refreshToken: String?
    let refreshTokenExpiresAtUnixMilli: ProtoInt64?

    func toDto() -> IssuedSessionDto {
        IssuedSessionDto(
            device: device?.toDto() ?? PairedDeviceDto(
                deviceId: "", name: "iPhone", platform: "ios",
                pairedAtUnixMilli: 0, lastSeenAtUnixMilli: 0, revoked: false
            ),
            accessToken: accessToken ?? "",
            accessTokenExpiresAtUnixMilli: accessTokenExpiresAtUnixMilli?.value ?? 0,
            refreshToken: refreshToken ?? "",
            refreshTokenExpiresAtUnixMilli: refreshTokenExpiresAtUnixMilli?.value ?? 0
        )
    }
}

private struct RemoteStatusWireResponse: Decodable {
    let enabled: Bool?
    let hostname: String?
    let magicDnsName: String?
    let tailscaleIps: [String]?
    let endpoint: String?
    let currentDevice: PairedDeviceWireModel?
}

private struct RevokeDeviceWireRequest: Encodable {
    let deviceId: String
}

private struct RevokeDeviceWireResponse: Decodable {
    let device: PairedDeviceWireModel?
}

private struct ProjectWireModel: Decodable {
    let projectId: String?
    let name: String?
    let rootPath: String?
    let open: Bool?
    let currentBranch: String?

    func toDto() -> ProjectDto {
        ProjectDto(
            projectId: projectId ?? "",
            name: name ?? "",
            rootPath: rootPath ?? "",
            isOpen: open ?? false,
            currentBranch: currentBranch ?? ""
        )
    }
}

private struct ListProjectsWireResponse: Decodable {
    let projects: [ProjectWireModel]?
}

private struct ListWorktreesWireRequest: Encodable {
    let project: String
}

private struct WorktreeWireModel: Decodable {
    let worktreeId: String?
    let projectId: String?
    let ownerName: String?
    let branch: String?
    let baseBranch: String?
    let checkoutPath: String?
    let repositoryPlace: String?

    func toDto() -> WorktreeDto {
        WorktreeDto(
            worktreeId: worktreeId ?? "",
            projectId: projectId ?? "",
            ownerName: ownerName ?? "",
            branch: branch ?? "",
            baseBranch: baseBranch ?? "",
            checkoutPath: checkoutPath ?? "",
            repositoryPlace: repositoryPlace ?? "."
        )
    }
}

private struct ListWorktreesWireResponse: Decodable {
    let worktrees: [WorktreeWireModel]?
}

private struct ListChangesWireRequest: Encodable {
    let project: String
    let worktreeId: String
    let range: String
}

private struct ChangedFileWireModel: Decodable {
    let path: String?
    let oldPath: String?
    let kind: String?
    let binary: Bool?
    let addedLines: Int32?
    let removedLines: Int32?
    let viewed: Bool?

    func toDto() -> ChangedFileSummaryDto {
        let mappedKind: ChangeKindVo
        switch kind {
        case "CHANGE_KIND_ADDED": mappedKind = .added
        case "CHANGE_KIND_MODIFIED": mappedKind = .modified
        case "CHANGE_KIND_DELETED": mappedKind = .deleted
        case "CHANGE_KIND_RENAMED": mappedKind = .renamed
        default: mappedKind = .unknown
        }
        return ChangedFileSummaryDto(
            path: path ?? "",
            oldPath: oldPath ?? "",
            kind: mappedKind,
            isBinary: binary ?? false,
            addedLines: addedLines ?? 0,
            removedLines: removedLines ?? 0,
            isViewed: viewed ?? false
        )
    }
}

private struct ListChangesWireResponse: Decodable {
    let files: [ChangedFileWireModel]?
    let fileCount: Int32?
    let addedLines: Int32?
    let removedLines: Int32?
    let viewedCount: Int32?
}

private struct MergeWorktreeWireRequest: Encodable {
    let worktreeId: String
    let remove: Bool
}

private struct MergeWorktreeWireResponse: Decodable {
    let outcome: String?
    let baseBranch: String?
    let mergedCommit: String?
    let conflictingPaths: [String]?
    let removed: Bool?
}

private struct RemoveWorktreeWireRequest: Encodable {
    let worktreeId: String
    let force: Bool
}

private struct ListAgentsWireRequest: Encodable {
    let projectId: String
}

private struct AgentIdWireRequest: Encodable {
    let agentId: String
}

private struct StartAgentWireRequest: Encodable {
    let projectId: String
    let name: String
    let workingDirectory: String
    let command: String
    let permissionLevel: String
}

private struct SendInputWireRequest: Encodable {
    let agentId: String
    let data: String
}

private struct AgentWireModel: Decodable {
    let agentId: String?
    let projectId: String?
    let name: String?
    let workingDirectory: String?
    let program: String?
    let model: String?
    let role: String?
    let status: String?
    let exitCode: Int32?
    let createdAtUnixMilli: ProtoInt64?

    func toDto() -> AgentDto {
        let mappedStatus: AgentStatusVo
        switch status {
        case "AGENT_STATUS_STARTING": mappedStatus = .starting
        case "AGENT_STATUS_RUNNING": mappedStatus = .running
        case "AGENT_STATUS_EXITED": mappedStatus = .exited
        case "AGENT_STATUS_QUEUED": mappedStatus = .queued
        case "AGENT_STATUS_FROZEN": mappedStatus = .frozen
        default: mappedStatus = .unknown
        }
        return AgentDto(
            agentId: agentId ?? "",
            projectId: projectId ?? "",
            name: name ?? "",
            workingDirectory: workingDirectory ?? "",
            program: program ?? "",
            model: model ?? "",
            role: role ?? "",
            status: mappedStatus,
            exitCode: exitCode,
            createdAtUnixMilli: createdAtUnixMilli?.value ?? 0
        )
    }
}

private struct ListAgentsWireResponse: Decodable {
    let agents: [AgentWireModel]?
    let frozenProjectIds: [String]?
}

private struct SingleAgentWireResponse: Decodable {
    let agent: AgentWireModel?
}

private struct StreamOutputWireChunk: Decodable {
    let data: String?
}

private struct StopDaemonWireResponse: Decodable {
    let processId: Int32?
}
