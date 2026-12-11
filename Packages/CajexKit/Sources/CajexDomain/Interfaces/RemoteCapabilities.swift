import Foundation

/// Behavior protocol abstracting all Connect-RPC remote communication with the Cajex Daemon over Tailscale.
public protocol IDaemonRemoteProxy: Sendable {
    func checkHealth(endpoint: DaemonEndpointVo) async throws -> DaemonHealthDto
    func pairDevice(endpoint: DaemonEndpointVo, code: String, deviceName: String, devicePlatform: String) async throws -> IssuedSessionDto
    func refreshDeviceToken(endpoint: DaemonEndpointVo, refreshToken: String) async throws -> IssuedSessionDto
    func getRemoteStatus(endpoint: DaemonEndpointVo, accessToken: String) async throws -> RemoteStatusDto
    func revokeDevice(endpoint: DaemonEndpointVo, accessToken: String, deviceId: String) async throws -> PairedDeviceDto

    func listProjects(endpoint: DaemonEndpointVo, accessToken: String) async throws -> [ProjectDto]
    func listWorktrees(endpoint: DaemonEndpointVo, accessToken: String, projectId: String) async throws -> [WorktreeDto]
    func listChanges(endpoint: DaemonEndpointVo, accessToken: String, projectId: String, worktreeId: String) async throws -> ChangeSummaryDto
    func mergeWorktree(endpoint: DaemonEndpointVo, accessToken: String, worktreeId: String, removeAfterMerge: Bool) async throws -> MergeWorktreeResultDto
    func removeWorktree(endpoint: DaemonEndpointVo, accessToken: String, worktreeId: String, force: Bool) async throws

    func listAgents(endpoint: DaemonEndpointVo, accessToken: String, projectId: String) async throws -> AgentListSnapshotDto
    func getAgent(endpoint: DaemonEndpointVo, accessToken: String, agentId: String) async throws -> AgentDto
    func startAgent(endpoint: DaemonEndpointVo, accessToken: String, input: StartAgentInputDto) async throws -> AgentDto
    func stopAgent(endpoint: DaemonEndpointVo, accessToken: String, agentId: String) async throws -> AgentDto
    func sendAgentInput(endpoint: DaemonEndpointVo, accessToken: String, input: SendAgentInputDto) async throws
    func streamAgentOutput(endpoint: DaemonEndpointVo, accessToken: String, agentId: String) -> AsyncThrowingStream<String, Error>

    func stopDaemon(endpoint: DaemonEndpointVo, accessToken: String) async throws -> Int32
}

/// Secure persistence protocol for device credentials (implemented via iOS Keychain; never UserDefaults).
public protocol ICredentialRepository: Sendable {
    func load() throws -> DeviceCredential?
    func save(_ credential: DeviceCredential) throws
    func clear() throws
}

/// Network path state reported by the mobile OS (detects Wi-Fi / 4G / 5G switches and offline transitions).
public struct NetworkPathSnapshotVo: Equatable, Sendable {
    public let isSatisfied: Bool
    public let interfaceSummary: String
    public let generation: Int

    public init(isSatisfied: Bool, interfaceSummary: String, generation: Int) {
        self.isSatisfied = isSatisfied
        self.interfaceSummary = interfaceSummary
        self.generation = generation
    }
}

/// Monitors mobile network path transitions so streams and snapshots recover cleanly across 4G/5G/Wi-Fi changes.
public protocol INetworkPathProxy: Sendable {
    func pathUpdates() -> AsyncStream<NetworkPathSnapshotVo>
}

/// Deterministic clock capability for domain expiry checks and testing.
public protocol IClockProxy: Sendable {
    func now() -> Date
}
