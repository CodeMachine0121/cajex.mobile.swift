import Foundation

/// Character-cell size of a terminal viewport (what the phone can show), used to resize an Agent's PTY.
public struct TerminalSizeVo: Equatable, Hashable, Sendable {
    public let columns: Int
    public let rows: Int

    /// Values are clamped to 1...1000 so a transient zero-size layout never asks the Daemon for a 0×0 PTY.
    public init(columns: Int, rows: Int) {
        self.columns = min(max(columns, 1), 1_000)
        self.rows = min(max(rows, 1), 1_000)
    }
}
