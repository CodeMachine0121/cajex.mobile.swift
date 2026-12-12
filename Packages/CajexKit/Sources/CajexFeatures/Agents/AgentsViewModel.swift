import Foundation
import Observation
import CajexDomain
import CajexApplication

@MainActor
@Observable
public final class AgentsViewModel {
    public private(set) var agents: [AgentDto] = []
    public private(set) var frozenProjectIds: Set<String> = []
    public private(set) var scopedProjectId: String
    public private(set) var isLoading: Bool = false
    public private(set) var isMutating: Bool = false
    public private(set) var errorMessage: String?
    public private(set) var feedbackMessage: String?

    private let agentUseCase: AgentControlUseCase
    private let connectionViewModel: ConnectionViewModel

    public init(
        agentUseCase: AgentControlUseCase,
        connectionViewModel: ConnectionViewModel,
        scopedProjectId: String = ""
    ) {
        self.agentUseCase = agentUseCase
        self.connectionViewModel = connectionViewModel
        self.scopedProjectId = scopedProjectId
    }

    public func isProjectFrozen(_ projectId: String) -> Bool {
        frozenProjectIds.contains(projectId)
    }

    public func updateScope(projectId: String) async {
        guard scopedProjectId != projectId else { return }
        scopedProjectId = projectId
        await reload()
    }

    public func reload() async {
        guard connectionViewModel.status.isAuthenticated else {
            agents = []
            frozenProjectIds = []
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let snapshot = try await agentUseCase.listAgents(projectId: scopedProjectId)
            agents = snapshot.agents
            frozenProjectIds = Set(snapshot.frozenProjectIds)
        } catch let domainError as DomainError {
            errorMessage = domainError.userMessage
            await connectionViewModel.handleAuthorizationFailureIfNeeded(domainError)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func startAgent(
        projectId: String,
        name: String,
        program: String,
        permissionLevel: String = "",
        workingDirectory: String
    ) async -> AgentDto? {
        isMutating = true
        errorMessage = nil
        feedbackMessage = nil
        defer { isMutating = false }

        do {
            let started = try await agentUseCase.startAgent(
                input: StartAgentInputDto(
                    projectId: projectId,
                    name: name,
                    workingDirectory: workingDirectory,
                    program: program,
                    permissionLevel: permissionLevel
                )
            )
            agents.insert(started, at: 0)
            feedbackMessage = "已啟動 Agent：\(started.name.isEmpty ? started.agentId : started.name)"
            return started
        } catch let domainError as DomainError {
            errorMessage = domainError.userMessage
            await connectionViewModel.handleAuthorizationFailureIfNeeded(domainError)
            return nil
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    public func stopAgent(agentId: String) async {
        isMutating = true
        errorMessage = nil
        feedbackMessage = nil
        defer { isMutating = false }

        do {
            let updated = try await agentUseCase.stopAgent(agentId: agentId)
            if let index = agents.firstIndex(where: { $0.agentId == updated.agentId }) {
                agents[index] = updated
            }
            feedbackMessage = "已停止 Agent：\(updated.name.isEmpty ? updated.agentId : updated.name)"
        } catch let domainError as DomainError {
            errorMessage = domainError.userMessage
            await connectionViewModel.handleAuthorizationFailureIfNeeded(domainError)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func freezeProject(projectId: String) async {
        await runFreezeMutation(projectId: projectId, freezeAll: false, freeze: true)
    }

    public func thawProject(projectId: String) async {
        await runFreezeMutation(projectId: projectId, freezeAll: false, freeze: false)
    }

    public func freezeAllProjects() async {
        await runFreezeMutation(projectId: nil, freezeAll: true, freeze: true)
    }

    public func thawAllProjects() async {
        await runFreezeMutation(projectId: nil, freezeAll: true, freeze: false)
    }

    public func clearFeedback() {
        errorMessage = nil
        feedbackMessage = nil
    }

    public func makeDetailViewModel(for agent: AgentDto) -> AgentDetailViewModel {
        AgentDetailViewModel(agent: agent, agentUseCase: agentUseCase, connectionViewModel: connectionViewModel)
    }

    private func runFreezeMutation(projectId: String?, freezeAll: Bool, freeze: Bool) async {
        isMutating = true
        errorMessage = nil
        feedbackMessage = nil
        defer { isMutating = false }

        do {
            let result: ProjectFreezeResultDto
            if freeze {
                result = try await agentUseCase.freezeProjects(projectId: projectId, freezeAll: freezeAll)
                frozenProjectIds.formUnion(result.projectIds)
                feedbackMessage = freezeAll
                    ? "已凍結全部專案（影響 \(result.agentCount) 個 Agents）"
                    : "已凍結專案（影響 \(result.agentCount) 個 Agents）"
            } else {
                result = try await agentUseCase.thawProjects(projectId: projectId, thawAll: freezeAll)
                frozenProjectIds.subtract(result.projectIds)
                feedbackMessage = freezeAll
                    ? "已解除全部專案凍結（影響 \(result.agentCount) 個 Agents）"
                    : "已解除專案凍結（影響 \(result.agentCount) 個 Agents）"
            }
            await reload()
        } catch let domainError as DomainError {
            errorMessage = domainError.userMessage
            await connectionViewModel.handleAuthorizationFailureIfNeeded(domainError)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// Manages one Agent's live output stream, automatic foreground/network stream recovery, snapshot sync,
/// and non-idempotent input delivery (including Ctrl+C).
@MainActor
@Observable
public final class AgentDetailViewModel {
    public private(set) var agent: AgentDto
    public private(set) var outputText: String = ""
    public private(set) var isStreaming: Bool = false
    public private(set) var isSendingInput: Bool = false
    public private(set) var statusBanner: String?
    public private(set) var errorMessage: String?

    public var inputText: String = ""

    private let agentUseCase: AgentControlUseCase
    private let connectionViewModel: ConnectionViewModel
    private var sessionDomain = AgentSessionDomain()
    private var streamTask: Task<Void, Never>?

    public init(agent: AgentDto, agentUseCase: AgentControlUseCase, connectionViewModel: ConnectionViewModel) {
        self.agent = agent
        self.agentUseCase = agentUseCase
        self.connectionViewModel = connectionViewModel
    }

    /// Rebuilds the output stream and pulls the latest Agent snapshot (called on initial appear, foreground resume, or 4G/5G switch).
    public func reconnectAndStream() async {
        stopStreaming()
        guard connectionViewModel.status.isAuthenticated else { return }

        errorMessage = nil
        statusBanner = "正在同步 Agent 狀態並建立串流..."

        do {
            agent = try await agentUseCase.getAgent(agentId: agent.agentId)
        } catch let domainError as DomainError {
            errorMessage = domainError.userMessage
            await connectionViewModel.handleAuthorizationFailureIfNeeded(domainError)
            return
        } catch {
            errorMessage = error.localizedDescription
            return
        }

        sessionDomain.resetForReconnect()
        outputText = ""
        isStreaming = true
        statusBanner = "串流連線中"

        let agentId = agent.agentId
        streamTask = Task { [weak self] in
            guard let self else { return }
            do {
                let stream = try await self.agentUseCase.streamOutput(agentId: agentId)
                self.statusBanner = nil
                for try await chunk in stream {
                    if Task.isCancelled { break }
                    self.sessionDomain.append(chunk: chunk)
                    self.outputText = self.sessionDomain.outputText
                }
                self.isStreaming = false
                // Refresh snapshot once stream closes so exit code / status is up to date.
                // Best-effort refresh: a failure here is already surfaced by the stream outcome, so it is safe to ignore.
                if let latest = try? await self.agentUseCase.getAgent(agentId: agentId) {
                    self.agent = latest
                }
            } catch is CancellationError {
                self.isStreaming = false
            } catch let domainError as DomainError {
                self.isStreaming = false
                self.errorMessage = domainError.userMessage
                await self.connectionViewModel.handleAuthorizationFailureIfNeeded(domainError)
            } catch {
                self.isStreaming = false
                self.errorMessage = error.localizedDescription
            }
        }
    }

    public func stopStreaming() {
        streamTask?.cancel()
        streamTask = nil
        isStreaming = false
    }

    public func sendTextInput(overrideText: String? = nil, appendNewline: Bool = true) async {
        let textToSend = overrideText ?? inputText
        guard !textToSend.isEmpty || appendNewline else { return }

        isSendingInput = true
        errorMessage = nil
        defer { isSendingInput = false }

        do {
            try await agentUseCase.sendInput(
                input: SendAgentInputDto(agentId: agent.agentId, text: textToSend, appendNewline: appendNewline)
            )
            if overrideText == nil {
                inputText = ""
            }
        } catch let domainError as DomainError {
            errorMessage = domainError.userMessage
            await connectionViewModel.handleAuthorizationFailureIfNeeded(domainError)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Sends ASCII ETX (`0x03`, Ctrl+C) to interrupt the foreground tool inside the Agent PTY.
    public func sendControlC() async {
        await sendTextInput(overrideText: "\u{03}", appendNewline: false)
    }

    public func stopAgent() async {
        errorMessage = nil
        do {
            agent = try await agentUseCase.stopAgent(agentId: agent.agentId)
        } catch let domainError as DomainError {
            errorMessage = domainError.userMessage
            await connectionViewModel.handleAuthorizationFailureIfNeeded(domainError)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
