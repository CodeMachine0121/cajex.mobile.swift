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
    public private(set) var pendingDeepLink: AppDeepLinkVo?

    private var boardTabsDomain = BoardTabsDomain()
    private var isResolvingDeepLink = false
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

    /// Open Boards for the scoped project, in open order.
    public var boards: [BoardDto] {
        boardTabsDomain.boards
    }

    /// Currently shown Board identifier (`nil` when the project has no open Board or Boards are not loaded).
    public var shownBoardId: String? {
        boardTabsDomain.shownBoardId
    }

    /// Currently shown Board, if any.
    public var shownBoard: BoardDto? {
        boardTabsDomain.shownBoard
    }

    /// Per-Board tab summaries computed from all agents of the scoped project.
    public var boardTabs: [BoardTabVo] {
        boardTabsDomain.tabs(for: agents)
    }

    /// Whether a Board is shown, and so can be closed.
    public var canCloseShownBoard: Bool {
        boardTabsDomain.canCloseShownBoard
    }

    /// Running/starting agents across the entire scoped project (for the Agents tab badge).
    public var totalRunningAgentsCount: Int {
        agents.filter { AgentListFilterVo.running.includes($0.status) }.count
    }

    /// Live agents (`starting`, `running`, `frozen`) on `boardId`.
    public func liveAgentCount(on boardId: String) -> Int {
        boardTabsDomain.liveAgentCount(on: boardId, in: agents)
    }

    /// Queued agents on `boardId`.
    public func queuedAgentCount(on boardId: String) -> Int {
        boardTabsDomain.queuedAgentCount(on: boardId, in: agents)
    }

    /// Active agents on the shown Board that match the filter, in the order the Daemon listed them.
    public func activeAgents(matching filter: AgentListFilterVo) -> [AgentDto] {
        listedAgents.filter { filter.includes($0.status) }
    }

    /// Exited agents on the shown Board, kept out of the default list and shown only on request.
    public var endedAgents: [AgentDto] {
        listedAgents.filter { $0.status.isEnded }
    }

    /// Every agent when no project is scoped (Boards belong to one project), otherwise the shown Board's agents.
    private var listedAgents: [AgentDto] {
        scopedProjectId.isEmpty ? agents : boardTabsDomain.agentsOnShownBoard(from: agents)
    }

    /// The Daemon refuses `StartAgent` for a project that is not open or without a Board, so a start entry is
    /// offered only for an open project with a Board shown.
    public func canStartAgent(in project: ProjectDto?) -> Bool {
        project?.isOpen == true && boardTabsDomain.shownBoard != nil
    }

    public func selectBoard(id boardId: String) {
        boardTabsDomain = boardTabsDomain.selecting(boardId: boardId)
    }

    public func selectBoard(for agent: AgentDto) {
        boardTabsDomain = boardTabsDomain.selectingBoard(for: agent)
    }

    /// Queues an incoming deep link or notification target until the workspace is authenticated and ready to navigate.
    public func enqueueDeepLink(_ deepLink: AppDeepLinkVo) {
        pendingDeepLink = deepLink
    }

    /// Resolves any queued deep link against the live `pendingDeepLink` state, consuming it only after `openAgent`
    /// completes so clearing the link cannot cancel the in-flight `GetAgent` / `reload()` requests and repeated triggers
    /// (e.g. `reconnectEpoch` finishing after `onChange`) never process the same link twice.
    public func resolvePendingDeepLinkIfReady() async -> AgentDto? {
        guard connectionViewModel.status.isAuthenticated, !isResolvingDeepLink else {
            return nil
        }
        isResolvingDeepLink = true
        defer { isResolvingDeepLink = false }

        var latestResolved: AgentDto?
        while let link = pendingDeepLink {
            guard !Task.isCancelled else { break }
            switch link {
            case .agent(let agentId):
                let resolved = await openAgent(agentId: agentId)
                guard !Task.isCancelled else { break }
                if pendingDeepLink == link {
                    pendingDeepLink = nil
                }
                if let resolved {
                    latestResolved = resolved
                }
            }
        }
        return latestResolved
    }

    /// Resolves an agent by id (from the current list or via `GetAgent`), ensures its project and Boards are loaded,
    /// selects its Board, and returns the resolved agent for navigation (e.g. from a deep link or notification).
    public func openAgent(agentId: String) async -> AgentDto? {
        guard connectionViewModel.status.isAuthenticated else { return nil }
        let resolved: AgentDto
        if let existing = agents.first(where: { $0.agentId == agentId }) {
            resolved = existing
        } else {
            do {
                resolved = try await agentUseCase.getAgent(agentId: agentId)
            } catch is CancellationError {
                return nil
            } catch let domainError as DomainError {
                errorMessage = domainError.userMessage
                await connectionViewModel.handleAuthorizationFailureIfNeeded(domainError)
                return nil
            } catch {
                errorMessage = error.localizedDescription
                return nil
            }
        }

        if !resolved.projectId.isEmpty && scopedProjectId != resolved.projectId {
            scopedProjectId = resolved.projectId
            boardTabsDomain = BoardTabsDomain()
            await reload()
        } else if !boardTabsDomain.hasBoards || !boards.contains(where: { $0.boardId == resolved.boardId }) {
            await reload()
        }

        boardTabsDomain = boardTabsDomain.selectingBoard(for: resolved)
        return agents.first(where: { $0.agentId == resolved.agentId }) ?? resolved
    }

    public func updateScope(projectId: String) async {
        guard scopedProjectId != projectId else { return }
        scopedProjectId = projectId
        boardTabsDomain = BoardTabsDomain()
        await reload()
    }

    public func syncScope(projectId: String) async {
        if scopedProjectId != projectId {
            boardTabsDomain = BoardTabsDomain()
        }
        scopedProjectId = projectId
        await reload()
    }

    public func reload() async {
        guard connectionViewModel.status.isAuthenticated else {
            agents = []
            frozenProjectIds = []
            boardTabsDomain = BoardTabsDomain()
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        let targetProjectId = scopedProjectId
        do {
            if !targetProjectId.isEmpty {
                async let snapshotTask = agentUseCase.listAgents(projectId: targetProjectId)
                async let boardsResultTask: Result<[BoardDto], Error> = {
                    do {
                        return .success(try await agentUseCase.listBoards(projectId: targetProjectId))
                    } catch {
                        return .failure(error)
                    }
                }()
                let snapshot = try await snapshotTask
                let boardsResult = await boardsResultTask
                guard scopedProjectId == targetProjectId else { return }
                agents = snapshot.agents
                frozenProjectIds = Set(snapshot.frozenProjectIds)
                switch boardsResult {
                case .success(let fetchedBoards):
                    boardTabsDomain = boardTabsDomain.applying(boards: fetchedBoards)
                case .failure(let boardError):
                    if boardError is CancellationError {
                        return
                    }
                    if let domainError = boardError as? DomainError {
                        errorMessage = domainError.userMessage
                        await connectionViewModel.handleAuthorizationFailureIfNeeded(domainError)
                    } else {
                        errorMessage = boardError.localizedDescription
                    }
                    boardTabsDomain = BoardTabsDomain()
                }
            } else {
                let snapshot = try await agentUseCase.listAgents(projectId: "")
                guard scopedProjectId == targetProjectId else { return }
                agents = snapshot.agents
                frozenProjectIds = Set(snapshot.frozenProjectIds)
                boardTabsDomain = BoardTabsDomain()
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

    public func startAgent(input: StartAgentInputDto) async -> AgentDto? {
        isMutating = true
        errorMessage = nil
        feedbackMessage = nil
        defer { isMutating = false }

        do {
            let started = try await agentUseCase.startAgent(input: input)
            agents.insert(started, at: 0)
            if !started.boardId.isEmpty && !boards.contains(where: { $0.boardId == started.boardId }) {
                let boardName = started.boardName.isEmpty ? input.board : started.boardName
                let created = BoardDto(boardId: started.boardId, projectId: started.projectId, name: boardName)
                boardTabsDomain = boardTabsDomain.addingAndShowing(created)
            }
            feedbackMessage = "已啟動 Agent：\(started.name.isEmpty ? started.agentId : started.name)"
            return started
        } catch is CancellationError {
            return nil
        } catch let domainError as DomainError {
            errorMessage = domainError.userMessage
            await connectionViewModel.handleAuthorizationFailureIfNeeded(domainError)
            return nil
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    @discardableResult
    public func openBoard(name: String) async -> BoardDto? {
        guard !scopedProjectId.isEmpty else {
            errorMessage = "請先選擇專案"
            return nil
        }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorMessage = DomainError.invalidArgument("board name must not be blank").userMessage
            return nil
        }

        isMutating = true
        errorMessage = nil
        feedbackMessage = nil
        defer { isMutating = false }

        do {
            let opened = try await agentUseCase.openBoard(
                input: OpenBoardInputDto(projectId: scopedProjectId, name: trimmed)
            )
            boardTabsDomain = boardTabsDomain.addingAndShowing(opened)
            feedbackMessage = "已開啟 Board：\(opened.name)"
            return opened
        } catch is CancellationError {
            return nil
        } catch let domainError as DomainError {
            errorMessage = domainError.userMessage
            await connectionViewModel.handleAuthorizationFailureIfNeeded(domainError)
            return nil
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    @discardableResult
    public func closeBoard(boardId: String) async -> Bool {
        guard !boardId.isEmpty else {
            errorMessage = DomainError.invalidArgument("there is no board to close").userMessage
            return false
        }
        guard !scopedProjectId.isEmpty else {
            errorMessage = "請先選擇專案"
            return false
        }

        isMutating = true
        errorMessage = nil
        feedbackMessage = nil
        defer { isMutating = false }

        let closingName = boards.first(where: { $0.boardId == boardId })?.name ?? boardId
        do {
            let result = try await agentUseCase.closeBoard(
                input: CloseBoardInputDto(projectId: scopedProjectId, boardId: boardId)
            )
            let remaining = boards.filter { $0.boardId != boardId }
            boardTabsDomain = boardTabsDomain.applying(boards: remaining)
            if result.stoppedAgentIds.isEmpty {
                feedbackMessage = "已關閉 Board：\(closingName)"
            } else {
                feedbackMessage = "已關閉 Board：\(closingName)（已停止 \(result.stoppedAgentIds.count) 個 Agent）"
            }
            await reload()
            return true
        } catch is CancellationError {
            return false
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
        feedbackMessage = nil
        defer { isMutating = false }

        do {
            let updated = try await agentUseCase.stopAgent(agentId: agentId)
            if let index = agents.firstIndex(where: { $0.agentId == updated.agentId }) {
                agents[index] = updated
            }
            feedbackMessage = "已停止 Agent：\(updated.name.isEmpty ? updated.agentId : updated.name)"
        } catch is CancellationError {
            return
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

    public func makeStartAgentViewModel(for project: ProjectDto) -> StartAgentViewModel {
        let targetBoard = boardTabsDomain.startAgentBoardName
        let displayBoardName = targetBoard
        return StartAgentViewModel(project: project, board: targetBoard, boardDisplayName: displayBoardName) { [weak self] input in
            guard let self else { return nil }
            let started = await self.startAgent(input: input)
            if started != nil {
                return nil
            }
            return self.errorMessage ?? "無法啟動 Agent，請檢查 Daemon 狀態後再試。"
        }
    }

    /// Reloads agents and Boards before presenting the Start Agent sheet so a Board closed by another client
    /// is never silently re-opened by `StartAgentRequest.board`.
    public func prepareStartAgentViewModel(for project: ProjectDto) async -> StartAgentViewModel {
        await reload()
        return makeStartAgentViewModel(for: project)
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
