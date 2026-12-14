import Foundation

/// Reason recorded by the Daemon when an Agent exits.
public enum AgentExitReasonVo: String, Equatable, Hashable, Sendable {
    case unspecified
    case processExited
    case stopped
    case interruptedByRestart
    case startFailed
    case daemonStopped
    case unknown
}
