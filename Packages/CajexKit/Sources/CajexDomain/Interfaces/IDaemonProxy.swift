import Foundation

/// Behavior protocol abstracting all remote communication with the Cajex Daemon (Connect-RPC over Tailscale).
public protocol IDaemonProxy: Sendable {
    func checkHealth(endpoint: DaemonEndpointVo) async throws -> DaemonHealthDto
    func pairDevice(endpoint: DaemonEndpointVo, code: String, deviceName: String, devicePlatform: String) async throws -> IssuedSessionDto
    func refreshDeviceToken(endpoint: DaemonEndpointVo, refreshToken: String) async throws -> IssuedSessionDto
    func getRemoteStatus(endpoint: DaemonEndpointVo, accessToken: String) async throws -> RemoteStatusDto
    func revokeDevice(endpoint: DaemonEndpointVo, accessToken: String, deviceId: String) async throws -> PairedDeviceDto

    func listProjects(endpoint: DaemonEndpointVo, accessToken: String) async throws -> [ProjectDto]
    func openProject(endpoint: DaemonEndpointVo, accessToken: String, projectId: String) async throws -> ProjectDto
    func closeProject(endpoint: DaemonEndpointVo, accessToken: String, projectId: String) async throws -> ProjectDto

    func listWorktrees(endpoint: DaemonEndpointVo, accessToken: String, projectId: String) async throws -> [WorktreeDto]
    func listChanges(endpoint: DaemonEndpointVo, accessToken: String, projectId: String, worktreeId: String) async throws -> ChangeSummaryDto
    func getFileChange(endpoint: DaemonEndpointVo, accessToken: String, projectId: String, worktreeId: String, path: String, includeLarge: Bool) async throws -> FileChangeDto
    func markViewed(endpoint: DaemonEndpointVo, accessToken: String, projectId: String, worktreeId: String, path: String) async throws
    func unmarkViewed(endpoint: DaemonEndpointVo, accessToken: String, projectId: String, worktreeId: String, path: String) async throws

    func listAgents(endpoint: DaemonEndpointVo, accessToken: String, projectId: String) async throws -> AgentListSnapshotDto
    func getAgent(endpoint: DaemonEndpointVo, accessToken: String, agentId: String) async throws -> AgentDto
    func startAgent(endpoint: DaemonEndpointVo, accessToken: String, input: StartAgentInputDto) async throws -> AgentDto
    func stopAgent(endpoint: DaemonEndpointVo, accessToken: String, agentId: String) async throws -> AgentDto
    func sendAgentInput(endpoint: DaemonEndpointVo, accessToken: String, input: SendAgentInputDto) async throws
    func resizeAgent(endpoint: DaemonEndpointVo, accessToken: String, input: ResizeAgentInputDto) async throws
    /// Raw PTY bytes: the Agent's recent scrollback replayed first, then live output. Never sanitized or re-chunked.
    func streamAgentOutput(endpoint: DaemonEndpointVo, accessToken: String, agentId: String) -> AsyncThrowingStream<Data, Error>
    func freezeProjects(endpoint: DaemonEndpointVo, accessToken: String, projectId: String?, freezeAll: Bool) async throws -> ProjectFreezeResultDto
    func thawProjects(endpoint: DaemonEndpointVo, accessToken: String, projectId: String?, thawAll: Bool) async throws -> ProjectFreezeResultDto
    func listBoards(endpoint: DaemonEndpointVo, accessToken: String, projectId: String, includeClosed: Bool) async throws -> [BoardDto]
    func openBoard(endpoint: DaemonEndpointVo, accessToken: String, projectId: String, name: String) async throws -> BoardDto
    func closeBoard(endpoint: DaemonEndpointVo, accessToken: String, projectId: String, boardId: String) async throws -> CloseBoardResultDto

    func stopDaemon(endpoint: DaemonEndpointVo, accessToken: String) async throws -> Int32
}
