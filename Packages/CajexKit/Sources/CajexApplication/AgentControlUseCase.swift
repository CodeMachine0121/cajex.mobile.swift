import Foundation
import CajexDomain

/// Coordinates Agent monitoring, live output streaming, start/stop lifecycle, and non-idempotent input delivery.
public actor AgentControlUseCase {
    private let connectionUseCase: ConnectionUseCase
    private let remoteProxy: any IDaemonRemoteProxy
    private var nonIdempotentGuard = NonIdempotentGuardDomain()

    public init(connectionUseCase: ConnectionUseCase, remoteProxy: any IDaemonRemoteProxy) {
        self.connectionUseCase = connectionUseCase
        self.remoteProxy = remoteProxy
    }

    public func listAgents(projectId: String = "") async throws -> AgentListSnapshotDto {
        try await connectionUseCase.executeAuthorized(isIdempotent: true) { endpoint, token in
            try await remoteProxy.listAgents(endpoint: endpoint, accessToken: token, projectId: projectId)
        }
    }

    public func getAgent(agentId: String) async throws -> AgentDto {
        try await connectionUseCase.executeAuthorized(isIdempotent: true) { endpoint, token in
            try await remoteProxy.getAgent(endpoint: endpoint, accessToken: token, agentId: agentId)
        }
    }

    /// Starts a new Agent on the remote host. Guarded against accidental duplicate creation on slow mobile links.
    public func startAgent(input: StartAgentInputDto) async throws -> AgentDto {
        let key = "start-agent:\(input.projectId):\(input.name)"
        try nonIdempotentGuard.begin(operationKey: key, label: "啟動 Agent")
        defer { nonIdempotentGuard.finish(operationKey: key) }

        return try await connectionUseCase.executeAuthorized(isIdempotent: false) { endpoint, token in
            try await remoteProxy.startAgent(endpoint: endpoint, accessToken: token, input: input)
        }
    }

    /// Stops a running Agent. Guarded against duplicate requests and never blindly auto-retried.
    public func stopAgent(agentId: String) async throws -> AgentDto {
        let key = "stop-agent:\(agentId)"
        try nonIdempotentGuard.begin(operationKey: key, label: "停止 Agent")
        defer { nonIdempotentGuard.finish(operationKey: key) }

        return try await connectionUseCase.executeAuthorized(isIdempotent: false) { endpoint, token in
            try await remoteProxy.stopAgent(endpoint: endpoint, accessToken: token, agentId: agentId)
        }
    }

    /// Sends text input or confirmation reply bytes into an Agent PTY.
    /// Strictly non-idempotent: rejects concurrent duplicate submissions and never auto-retries on timeout.
    public func sendInput(input: SendAgentInputDto) async throws {
        let key = "send-input:\(input.agentId)"
        try nonIdempotentGuard.begin(operationKey: key, label: "送出輸入至 Agent")
        defer { nonIdempotentGuard.finish(operationKey: key) }

        try await connectionUseCase.executeAuthorized(isIdempotent: false) { endpoint, token in
            try await remoteProxy.sendAgentInput(endpoint: endpoint, accessToken: token, input: input)
        }
    }

    /// Opens a fresh Connect-RPC server output stream for the given Agent (re-called after foreground/network switches).
    public func streamOutput(agentId: String) async throws -> AsyncThrowingStream<String, Error> {
        let context = try await connectionUseCase.authorizedStreamContext()
        return remoteProxy.streamAgentOutput(endpoint: context.endpoint, accessToken: context.accessToken, agentId: agentId)
    }
}
