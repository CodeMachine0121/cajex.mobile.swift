import Foundation

/// Technical capability that turns raw PTY output into text that is readable on a mobile screen.
public protocol ITerminalTextSanitizer: Sendable {
    func sanitize(_ raw: String) -> String
}
