import Foundation

/// Status filter for the agent list. Every filter covers active agents only; ended agents are listed apart.
public enum AgentListFilterVo: String, CaseIterable, Identifiable, Sendable {
    case all
    case running
    case queued

    public var id: String { rawValue }

    public var displayLabel: String {
        switch self {
        case .all: return "全部"
        case .running: return "執行中"
        case .queued: return "排隊中"
        }
    }

    public func includes(_ status: AgentStatusVo) -> Bool {
        guard !status.isEnded else { return false }
        switch self {
        case .all: return true
        case .running: return status == .running || status == .starting
        case .queued: return status == .queued || status == .frozen
        }
    }
}
