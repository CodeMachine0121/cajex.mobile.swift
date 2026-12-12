import Foundation
import Observation
import CajexDomain
import CajexApplication

/// Drives one Agent's terminal: the raw PTY output stream (rebuilt on foreground / network recovery), the phone's
/// keystrokes sent back as raw bytes, and resizing the Agent's PTY to the phone's terminal size.
@MainActor
@Observable
public final class AgentDetailViewModel {
    public private(set) var agent: AgentDto
    public private(set) var isStreaming: Bool = false
    public private(set) var statusBanner: String?
    public private(set) var errorMessage: String?
    /// Mirrors the accessory bar's sticky Ctrl so the bar can show it armed.
    public private(set) var isControlArmed: Bool = false
    /// Terminal font size in points; changing it changes the cell grid, which resizes the PTY.
    public private(set) var fontSize: Double = 13

    public let fontSizeRange: ClosedRange<Double> = 8...24

    private let agentUseCase: AgentControlUseCase
    private let connectionViewModel: ConnectionViewModel
    @ObservationIgnored private var keyboard = TerminalKeyboardDomain()
    @ObservationIgnored private var streamTask: Task<Void, Never>?

    /// The terminal screen; output arriving before it attaches waits in `pendingOutput`.
    @ObservationIgnored private var outputSink: (@MainActor (TerminalOutputEventVo) -> Void)?
    @ObservationIgnored private var pendingOutput: [TerminalOutputEventVo] = []
    @ObservationIgnored private var pendingOutputByteCount = 0
    private let pendingOutputByteLimit = 4 * 1024 * 1024

    /// Keystrokes typed while a send is in flight are coalesced into the next send, in order.
    @ObservationIgnored private var pendingInput = Data()
    @ObservationIgnored private var inputTask: Task<Void, Never>?

    @ObservationIgnored private var latestTerminalSize: TerminalSizeVo?
    @ObservationIgnored private var appliedTerminalSize: TerminalSizeVo?
    @ObservationIgnored private var resizeTask: Task<Void, Never>?
    /// Rotation, keyboard show / hide and pinch-zoom report many sizes in a burst; only the settled one is sent.
    private let resizeDebounce: Duration

    public init(
        agent: AgentDto,
        agentUseCase: AgentControlUseCase,
        connectionViewModel: ConnectionViewModel,
        resizeDebounce: Duration = .milliseconds(150)
    ) {
        self.agent = agent
        self.agentUseCase = agentUseCase
        self.connectionViewModel = connectionViewModel
        self.resizeDebounce = resizeDebounce
    }

    /// Whether the Agent has a running program that can receive keystrokes (a queued Agent has not been launched yet).
    public var acceptsInput: Bool {
        agent.status.acceptsInput
    }

    // MARK: - Output

    /// Connects the terminal screen. Output that arrived before it attached is delivered first.
    public func attachTerminal(_ sink: @escaping @MainActor (TerminalOutputEventVo) -> Void) {
        outputSink = sink
        let backlog = pendingOutput
        pendingOutput = []
        pendingOutputByteCount = 0
        for event in backlog {
            sink(event)
        }
    }

    public func detachTerminal() {
        outputSink = nil
    }

    /// Rebuilds the output stream and pulls the latest Agent snapshot (called on initial appear, foreground resume,
    /// or a network path change). The screen is reset first, because the Daemon replays the recent scrollback on connect.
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
        } catch {
            statusBanner = nil
            await present(error)
            return
        }

        emit(.reset)
        isStreaming = true
        statusBanner = "串流連線中"
        // The PTY may have been resized by another viewer while this one was away; claim it again.
        appliedTerminalSize = nil
        scheduleResize()

        let useCase = self.agentUseCase
        let agentId = self.agent.agentId
        streamTask = Task { [weak self] in
            do {
                let stream = try await useCase.streamOutput(agentId: agentId)
                guard let self else { return }
                self.statusBanner = nil
                for try await chunk in stream {
                    if Task.isCancelled { break }
                    self.emit(.output(chunk))
                }
                self.isStreaming = false
                // Refresh the snapshot once the stream closes so the exit code / status is up to date.
                // Best-effort refresh: a failure here is already surfaced by the stream outcome, so it is safe to ignore.
                if let latest = try? await useCase.getAgent(agentId: agentId) {
                    self.agent = latest
                }
            } catch is CancellationError {
                self?.isStreaming = false
                self?.statusBanner = nil
            } catch {
                guard let self else { return }
                self.isStreaming = false
                self.statusBanner = nil
                await self.present(error)
            }
        }
    }

    public func stopStreaming() {
        streamTask?.cancel()
        streamTask = nil
        resizeTask?.cancel()
        resizeTask = nil
        isStreaming = false
    }

    private func emit(_ event: TerminalOutputEventVo) {
        if let outputSink {
            outputSink(event)
            return
        }
        switch event {
        case .reset:
            pendingOutput = [.reset]
            pendingOutputByteCount = 0
        case .output(let bytes):
            pendingOutput.append(event)
            pendingOutputByteCount += bytes.count
            // Without a screen attached, keep only the most recent output; the next reconnect replays it anyway.
            while pendingOutputByteCount > pendingOutputByteLimit, let first = pendingOutput.first {
                pendingOutput.removeFirst()
                if case .output(let dropped) = first {
                    pendingOutputByteCount -= dropped.count
                }
            }
        }
    }

    // MARK: - Input

    /// Bytes produced by the terminal's own keyboard handling (typed text, Return, Backspace, paste).
    public func sendTyped(_ bytes: Data) {
        enqueueInput(keyboard.encode(typed: bytes))
    }

    /// Text from an accessory-bar symbol key (`|`, `~`, `-`…), subject to the sticky Ctrl like typed text.
    public func type(_ text: String) {
        enqueueInput(keyboard.encode(typed: Data(text.utf8)))
    }

    public func press(_ key: TerminalKeyVo, applicationCursorKeys: Bool = false) {
        enqueueInput(keyboard.encode(key: key, applicationCursorKeys: applicationCursorKeys))
    }

    public func toggleControl() {
        keyboard.toggleControl()
        isControlArmed = keyboard.isControlArmed
    }

    /// Sends immediately when idle; bytes typed during an in-flight send ride along with the next one.
    /// Input is never re-sent after a failure (it is not idempotent); bytes still queued then are dropped.
    private func enqueueInput(_ bytes: Data) {
        isControlArmed = keyboard.isControlArmed
        guard acceptsInput, !bytes.isEmpty else { return }
        pendingInput.append(bytes)
        guard inputTask == nil else { return }

        let useCase = self.agentUseCase
        inputTask = Task { [weak self] in
            while let self, !self.pendingInput.isEmpty {
                let batch = self.pendingInput
                self.pendingInput = Data()
                do {
                    try await useCase.sendInput(input: SendAgentInputDto(agentId: self.agent.agentId, bytes: batch))
                } catch {
                    self.pendingInput = Data()
                    if !(error is CancellationError) {
                        await self.present(error)
                    }
                }
            }
            self?.inputTask = nil
        }
    }

    // MARK: - Size

    public func setFontSize(_ size: Double) {
        fontSize = min(max(size, fontSizeRange.lowerBound), fontSizeRange.upperBound)
    }

    /// The terminal screen's cell grid changed (layout, rotation, keyboard, font). The PTY follows after the burst settles.
    public func terminalSizeChanged(_ size: TerminalSizeVo) {
        latestTerminalSize = size
        scheduleResize()
    }

    private func scheduleResize() {
        resizeTask?.cancel()
        let debounce = resizeDebounce
        let useCase = self.agentUseCase
        resizeTask = Task { [weak self] in
            do {
                try await Task.sleep(for: debounce)
            } catch {
                return // Superseded by a newer size or the screen went away.
            }
            // Only a launched program has a PTY to resize.
            guard let self,
                  let size = self.latestTerminalSize,
                  size != self.appliedTerminalSize,
                  self.acceptsInput,
                  self.connectionViewModel.status.isAuthenticated
            else { return }
            do {
                try await useCase.resizeAgent(input: ResizeAgentInputDto(agentId: self.agent.agentId, size: size))
                self.appliedTerminalSize = size
            } catch {
                // Best effort, so no error banner: a failed resize only leaves the old size, and the next size change
                // or reconnect retries it. An authorization failure still has to reach the connection flow.
                if let domainError = error as? DomainError {
                    await self.connectionViewModel.handleAuthorizationFailureIfNeeded(domainError)
                }
            }
        }
    }

    // MARK: - Lifecycle

    public func stopAgent() async {
        errorMessage = nil
        do {
            agent = try await agentUseCase.stopAgent(agentId: agent.agentId)
        } catch is CancellationError {
            return
        } catch {
            await present(error)
        }
    }

    private func present(_ error: Error) async {
        if let domainError = error as? DomainError {
            errorMessage = domainError.userMessage
            await connectionViewModel.handleAuthorizationFailureIfNeeded(domainError)
        } else {
            errorMessage = error.localizedDescription
        }
    }
}
