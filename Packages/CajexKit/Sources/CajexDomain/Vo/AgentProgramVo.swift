import Foundation

/// Selectable Agent Program option for launching a remote Agent.
/// Raw values match the `command` wire values accepted by Cajex Daemon's `AgentService/StartAgent`.
public enum AgentProgramVo: String, Equatable, Hashable, Identifiable, Sendable {
    case daemonDefault = ""
    case claudeCode = "claude-code"
    case antigravity = "antigravity"
    case codex = "codex"
    case junie = "junie"
    case opencode = "opencode"

    public var id: String { rawValue }

    public var displayLabel: String {
        switch self {
        case .daemonDefault: return "預設（Daemon 設定）"
        case .claudeCode: return "claude-code"
        case .antigravity: return "antigravity"
        case .codex: return "codex"
        case .junie: return "junie"
        case .opencode: return "opencode"
        }
    }
}
