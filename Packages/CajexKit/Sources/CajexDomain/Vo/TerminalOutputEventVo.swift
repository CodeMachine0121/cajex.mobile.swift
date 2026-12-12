import Foundation

/// What the terminal screen must do next with an Agent's PTY output.
public enum TerminalOutputEventVo: Equatable, Sendable {
    /// Clear the screen and scrollback: a fresh stream is about to replay the Agent's recent output.
    case reset
    /// Raw PTY bytes, exactly as the Daemon sent them (escape sequences and partial UTF-8 included).
    case output(Data)
}
