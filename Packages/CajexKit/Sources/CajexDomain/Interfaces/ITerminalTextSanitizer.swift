import Foundation

/// Technical capability that turns raw PTY output into text that is readable on a mobile screen.
///
/// Output keeps only printable text, `\n`, `\r`, `\t`, backspace (`0x08`) and these canonical line-editing
/// CSI sequences, which `AgentSessionDomain` interprets: `ESC[<n>A` / `B` / `C` / `D` (cursor up / down /
/// forward / back), `ESC[<n>G` (cursor column), `ESC[<n>K` (erase in line) and `ESC[<n>J` (erase in display).
/// Every other escape sequence (colors, OSC titles, private modes…) is removed.
public protocol ITerminalTextSanitizer: Sendable {
    func sanitize(_ raw: String) -> String

    /// Sanitizes `bytes` (the previous slice's `unconsumedBytes` followed by newly received bytes).
    func sanitizeStream(_ bytes: Data) -> TerminalStreamChunkVo
}
