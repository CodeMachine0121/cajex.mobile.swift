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

    /// Active agents that match the filter, in the order the Daemon listed them.
    public func activeAgents(matching filter: AgentListFilterVo) -> [AgentDto] {
        agents.filter { filter.includes($0.status) }
    }

    /// Exited agents, kept out of the default list and shown only on request.
    public var endedAgents: [AgentDto] {
        agents.filter { $0.status.isEnded }
    }

    /// The Daemon refuses `StartAgent` for a project that is not open, so a closed project offers no start entry.
    public func canStartAgent(in project: ProjectDto?) -> Bool {
        project?.isOpen == true
    }

    public func updateScope(projectId: String) async {
        guard scopedProjectId != projectId else { return }
        scopedProjectId = projectId
        await reload()
    }

    public func syncScope(projectId: String) async {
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
        StartAgentViewModel(project: project) { [weak self] input in
            guard let self else { return nil }
            let started = await self.startAgent(input: input)
            if started != nil {
                return nil
            }
            return self.errorMessage ?? "無法啟動 Agent，請檢查 Daemon 狀態後再試。"
        }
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
