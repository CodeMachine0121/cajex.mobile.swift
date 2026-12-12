import Foundation

public enum AgentStatusVo: String, Equatable, Hashable, Sendable {
    case starting
    case running
    case exited
    case queued
    case frozen
    case unknown

    public var isLive: Bool {
        self == .starting || self == .running || self == .queued || self == .frozen
    }

    /// Whether the agent has finished for good. Every other status, `unknown` included, counts as active
    /// so the agent list never hides an agent it cannot classify.
    public var isEnded: Bool {
        self == .exited
    }

    /// Whether the agent has a program that can receive terminal input. A queued agent has not been launched yet,
    /// so the Daemon refuses `SendInput` for it; a frozen agent is paused and receives the input once thawed.
    public var acceptsInput: Bool {
        self == .starting || self == .running || self == .frozen
    }

    public var displayLabel: String {
        switch self {
        case .starting: return "啟動中"
        case .running: return "執行中"
        case .exited: return "已結束"
        case .queued: return "排隊中"
        case .frozen: return "已凍結"
        case .unknown: return "未知"
        }
    }
}
