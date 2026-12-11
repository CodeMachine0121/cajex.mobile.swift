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
