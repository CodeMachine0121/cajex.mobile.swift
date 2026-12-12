import Foundation

/// Selectable Permission Level for a remote Agent.
/// Raw values match Cajex Daemon's `agentprogram` permission level identifiers.
public enum AgentPermissionLevelVo: String, Equatable, Hashable, Identifiable, Sendable {
    case programDefault = ""
    case askEveryTime = "ask_every_time"
    case approveEdits = "approve_edits"
    case auto = "auto"
    case approveEverything = "approve_everything"

    public var id: String { rawValue }

    /// Full label shown in selection pickers.
    public var displayLabel: String {
        switch self {
        case .programDefault: return "預設（依 Program 設定）"
        case .askEveryTime: return "Ask Every Time（每次確認）"
        case .approveEdits: return "Approve Edits（自動編輯檔案）"
        case .auto: return "Auto（自動執行指令）"
        case .approveEverything: return "Approve Everything（完全自主）"
        }
    }

    /// Concise label shown in list cards and badges.
    public var shortDisplayLabel: String {
        switch self {
        case .programDefault: return "預設"
        case .askEveryTime: return "Ask Every Time"
        case .approveEdits: return "Approve Edits"
        case .auto: return "Auto"
        case .approveEverything: return "Approve Everything"
        }
    }
}
