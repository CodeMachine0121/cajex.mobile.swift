import Foundation
import Observation
import CajexDomain
import CajexApplication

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
        } catch is CancellationError {
            statusBanner = nil
            return
        } catch let domainError as DomainError {
            statusBanner = nil
            errorMessage = domainError.userMessage
            await connectionViewModel.handleAuthorizationFailureIfNeeded(domainError)
            return
        } catch {
            statusBanner = nil
            errorMessage = error.localizedDescription
            return
        }

        sessionDomain.resetForReconnect()
        outputText = ""
        isStreaming = true
        statusBanner = "串流連線中"

        let useCase = self.agentUseCase
        let agentId = self.agent.agentId
        streamTask = Task { [weak self] in
            do {
                let stream = try await useCase.streamOutput(agentId: agentId)
                if let self {
                    self.statusBanner = nil
                } else {
                    return
                }
                for try await chunk in stream {
                    if Task.isCancelled { break }
                    guard let self else { break }
                    self.sessionDomain.append(chunk: chunk)
                    self.outputText = self.sessionDomain.outputText
                }
                if let self {
                    self.isStreaming = false
                } else {
                    return
                }
                // Refresh snapshot once stream closes so exit code / status is up to date.
                // Best-effort refresh: a failure here is already surfaced by the stream outcome, so it is safe to ignore.
                if let latest = try? await useCase.getAgent(agentId: agentId) {
                    self?.agent = latest
                }
            } catch is CancellationError {
                self?.isStreaming = false
                self?.statusBanner = nil
            } catch let domainError as DomainError {
                guard let self else { return }
                self.isStreaming = false
                self.statusBanner = nil
                self.errorMessage = domainError.userMessage
                await self.connectionViewModel.handleAuthorizationFailureIfNeeded(domainError)
            } catch {
                guard let self else { return }
                self.isStreaming = false
                self.statusBanner = nil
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
        } catch is CancellationError {
            return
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
        } catch is CancellationError {
            return
        } catch let domainError as DomainError {
            errorMessage = domainError.userMessage
            await connectionViewModel.handleAuthorizationFailureIfNeeded(domainError)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
