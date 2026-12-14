import Foundation

/// Pure domain model for Board tabs on the Agents screen:
/// - Orders open Boards with Main (`boardId == ""`) first, followed by open order.
/// - Tracks the currently shown Board and falls back right-else-left when the shown Board disappears.
/// - Computes per-Board summaries: live agent count (`starting`, `running`, `frozen`), warning state
///   (frozen, non-zero exit, start failed, or interrupted by restart; never stopped or clean daemon stop),
///   and done state (`✓` when every agent has ended and there is at least one agent).
public struct BoardTabsDomain: Equatable, Sendable {
    public let boards: [BoardDto]
    public let shownBoardId: String?

    public init(boards: [BoardDto] = [], shownBoardId: String? = nil) {
        var seenIds = Set<String>()
        var mainBoards: [BoardDto] = []
        var otherBoards: [(offset: Int, board: BoardDto)] = []

        for (index, board) in boards.enumerated() where !board.isClosed {
            guard seenIds.insert(board.boardId).inserted else { continue }
            if board.isMain {
                mainBoards.append(board)
            } else {
                otherBoards.append((offset: index, board: board))
            }
        }

        let orderedOthers: [BoardDto]
        if otherBoards.allSatisfy({ $0.board.createdAtUnixMilli > 0 }) {
            orderedOthers = otherBoards
                .sorted { lhs, rhs in
                    if lhs.board.createdAtUnixMilli != rhs.board.createdAtUnixMilli {
                        return lhs.board.createdAtUnixMilli < rhs.board.createdAtUnixMilli
                    }
                    return lhs.offset < rhs.offset
                }
                .map(\.board)
        } else {
            orderedOthers = otherBoards.map(\.board)
        }

        let normalized = mainBoards + orderedOthers
        self.boards = normalized

        if normalized.isEmpty {
            self.shownBoardId = nil
        } else if let requested = shownBoardId, normalized.contains(where: { $0.boardId == requested }) {
            self.shownBoardId = requested
        } else {
            self.shownBoardId = normalized[0].boardId
        }
    }

    public var hasBoards: Bool {
        !boards.isEmpty
    }

    public var shownBoard: BoardDto? {
        guard let shownBoardId else { return nil }
        return boards.first { $0.boardId == shownBoardId }
    }

    /// Main cannot be closed.
    public var canCloseShownBoard: Bool {
        shownBoard.map { !$0.isMain } ?? false
    }

    /// Board name to pass to `StartAgentRequest.board` (empty for Main so a Root Agent joins Main).
    public var startAgentBoardName: String {
        guard let shown = shownBoard, !shown.isMain else { return "" }
        return shown.name
    }

    /// Updates open Boards while keeping the shown Board by id; if it disappeared, selects its right neighbour,
    /// otherwise its left neighbour.
    public func applying(boards newBoards: [BoardDto]) -> BoardTabsDomain {
        let candidate = BoardTabsDomain(boards: newBoards, shownBoardId: shownBoardId)
        guard !candidate.boards.isEmpty else {
            return candidate
        }
        if let shownBoardId, candidate.boards.contains(where: { $0.boardId == shownBoardId }) {
            return candidate
        }
        if let shownBoardId, let previousIndex = boards.firstIndex(where: { $0.boardId == shownBoardId }) {
            let fallbackBoard = candidate.boards[min(previousIndex, candidate.boards.count - 1)]
            return BoardTabsDomain(boards: candidate.boards, shownBoardId: fallbackBoard.boardId)
        }
        return candidate
    }

    /// Adds or updates a newly opened Board and selects it.
    public func addingAndShowing(_ board: BoardDto) -> BoardTabsDomain {
        guard !board.isClosed else { return self }
        var updated = boards
        if let existingIndex = updated.firstIndex(where: { $0.boardId == board.boardId }) {
            updated[existingIndex] = board
        } else {
            updated.append(board)
        }
        return BoardTabsDomain(boards: updated, shownBoardId: board.boardId)
    }

    /// Selects an open Board by its identifier; ignores unknown identifiers.
    public func selecting(boardId: String) -> BoardTabsDomain {
        guard boards.contains(where: { $0.boardId == boardId }) else { return self }
        return BoardTabsDomain(boards: boards, shownBoardId: boardId)
    }

    /// Selects the Board holding `agent` when that Board is open.
    public func selectingBoard(for agent: AgentDto) -> BoardTabsDomain {
        selecting(boardId: agent.boardId)
    }

    /// Filters `agents` to those belonging to the currently shown Board.
    /// When no Boards are loaded yet, returns `agents` unfiltered.
    public func agentsOnShownBoard(from agents: [AgentDto]) -> [AgentDto] {
        guard let shownBoardId else { return agents }
        return agents.filter { $0.boardId == shownBoardId }
    }

    /// Counts live agents (`starting`, `running`, `frozen`; excluding `queued` and `exited`) on `boardId`.
    public func liveAgentCount(on boardId: String, in agents: [AgentDto]) -> Int {
        agents.reduce(into: 0) { count, agent in
            guard agent.boardId == boardId else { return }
            if agent.status == .starting || agent.status == .running || agent.status == .frozen {
                count += 1
            }
        }
    }

    /// Counts queued agents on `boardId` (useful for close confirmation messaging).
    public func queuedAgentCount(on boardId: String, in agents: [AgentDto]) -> Int {
        agents.reduce(into: 0) { count, agent in
            if agent.boardId == boardId && agent.status == .queued {
                count += 1
            }
        }
    }

    /// Computes summary tab value objects for every open Board from all agents of the current project.
    public func tabs(for agents: [AgentDto]) -> [BoardTabVo] {
        boards.map { board in
            var totalCount = 0
            var liveCount = 0
            var endedCount = 0
            var hasWarning = false

            for agent in agents where agent.boardId == board.boardId {
                totalCount += 1
                if agent.status == .starting || agent.status == .running || agent.status == .frozen {
                    liveCount += 1
                }
                if agent.status.isEnded {
                    endedCount += 1
                }
                if agent.status == .frozen {
                    hasWarning = true
                } else if agent.status == .exited {
                    switch agent.exitReason {
                    case .stopped, .daemonStopped:
                        break
                    case .startFailed, .interruptedByRestart:
                        hasWarning = true
                    case .processExited, .unspecified, .unknown:
                        if let exitCode = agent.exitCode, exitCode != 0 {
                            hasWarning = true
                        }
                    }
                }
            }

            return BoardTabVo(
                boardId: board.boardId,
                name: board.name,
                liveCount: liveCount,
                hasWarning: hasWarning,
                isDone: totalCount > 0 && endedCount == totalCount,
                isShown: shownBoardId == board.boardId
            )
        }
    }
}
