import Foundation
import Observation
import CajexDomain
import CajexApplication

@MainActor
@Observable
public final class AgentsViewModel {
    public private(set) var agents: [AgentDto] = []
    public private(set) var frozenProjectIds: Set<String> = []
    public private(set) var isLoading: Bool = false
    public private(set) var isMutating: Bool = false
    public private(set) var errorMessage: String?

    private let agentUseCase: AgentControlUseCase
    private let connectionViewModel: ConnectionViewModel
    private let scopedProjectId: String

    public init(
        agentUseCase: AgentControlUseCase,
        connectionViewModel: ConnectionViewModel,
        scopedProjectId: String = ""
    ) {
        self.agentUseCase = agentUseCase
        self.connectionViewModel = connectionViewModel
        self.scopedProjectId = scopedProjectId
    }

    public func reload() async {
        guard connectionViewModel.status.isAuthenticated else {
            agents = []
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

    public func startAgent(projectId: String, name: String, program: String, workingDirectory: String) async -> Bool {
        isMutating = true
        errorMessage = nil
        defer { isMutating = false }

        do {
            let started = try await agentUseCase.startAgent(
                input: StartAgentInputDto(
                    projectId: projectId,
                    name: name,
                    workingDirectory: workingDirectory,
                    program: program
                )
            )
            agents.insert(started, at: 0)
            return true
        } catch let domainError as DomainError {
            errorMessage = domainError.userMessage
            await connectionViewModel.handleAuthorizationFailureIfNeeded(domainError)
            return false
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    public func stopAgent(agentId: String) async {
        isMutating = true
        errorMessage = nil
        defer { isMutating = false }

        do {
            let updated = try await agentUseCase.stopAgent(agentId: agentId)
            if let index = agents.firstIndex(where: { $0.agentId == updated.agentId }) {
                agents[index] = updated
            }
        } catch let domainError as DomainError {
            errorMessage = domainError.userMessage
            await connectionViewModel.handleAuthorizationFailureIfNeeded(domainError)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func makeDetailViewModel(for agent: AgentDto) -> AgentDetailViewModel {
        AgentDetailViewModel(agent: agent, agentUseCase: agentUseCase, connectionViewModel: connectionViewModel)
    }
}

/// Manages one Agent's live output stream, automatic foreground/network stream recovery, snapshot sync,
/// and non-idempotent input delivery.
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
