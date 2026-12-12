import Foundation

/// Bounded, line-oriented output buffer for viewing an Agent's terminal output on mobile.
///
/// Interprets the small set of terminal line-editing controls that survive sanitizing (`\r`, `\n`, `\t`,
/// backspace, and the CSI cursor / erase sequences documented on `ITerminalTextSanitizer`), so spinners,
/// progress bars and TUI redraws overwrite their line in place instead of piling up as garbage.
/// Each chunk is parsed exactly once; only the lines it touches change, and every line keeps a stable id.
public struct AgentSessionDomain: Equatable, Sendable {
    private enum EscapeState: Equatable, Sendable {
        case none
        case escape
        case controlSequence(parameters: String)
    }

    private var rows: [TerminalLineVo]
    private var activeRow: Int
    private var activeScalars: [Unicode.Scalar]
    private var column: Int
    private var nextLineId: Int
    private var escapeState: EscapeState
    private let maxLines: Int
    private let maxColumns: Int
    private let trimSlack = 256
    private let tabWidth = 8

    /// - Parameters:
    ///   - maxLines: lines retained; older lines are dropped (in batches, to keep trimming amortized).
    ///   - maxColumns: longer lines are soft-wrapped so a single runaway line cannot blow up layout.
    public init(maxLines: Int = 3_000, maxColumns: Int = 1_000) {
        self.maxLines = max(100, maxLines)
        self.maxColumns = max(80, maxColumns)
        self.rows = [TerminalLineVo(id: 0, text: "")]
        self.activeRow = 0
        self.activeScalars = []
        self.column = 0
        self.nextLineId = 1
        self.escapeState = .none
    }

    /// Current lines, oldest first. A trailing empty line under the cursor is omitted.
    public var lines: [TerminalLineVo] {
        var result = rows
        result[activeRow] = TerminalLineVo(
            id: rows[activeRow].id,
            text: String(String.UnicodeScalarView(activeScalars))
        )
        if activeRow == result.count - 1 && activeScalars.isEmpty {
            result.removeLast()
        }
        return result
    }

    public mutating func append(chunk: String) {
        for scalar in chunk.unicodeScalars {
            switch escapeState {
            case .none:
                switch scalar {
                case "\u{1B}": escapeState = .escape
                case "\n": moveToNextLine()
                case "\r": column = 0
                case "\u{08}": column = max(0, column - 1)
                case "\t":
                    let spaces = tabWidth - (column % tabWidth)
                    for _ in 0..<spaces { write(" ") }
                default:
                    if scalar.value >= 0x20 && scalar.value != 0x7F {
                        write(scalar)
                    }
                }
            case .escape:
                escapeState = scalar == "[" ? .controlSequence(parameters: "") : .none
            case .controlSequence(let parameters):
                if (0x40...0x7E).contains(scalar.value) {
                    escapeState = .none
                    applyControlSequence(parameters: parameters, final: scalar)
                } else if parameters.count < 32 {
                    escapeState = .controlSequence(parameters: parameters + String(scalar))
                } else {
                    // Runaway sequence: abandon it rather than buffering unbounded input.
                    escapeState = .none
                }
            }
        }
    }

    public mutating func resetForReconnect() {
        self = AgentSessionDomain(maxLines: maxLines, maxColumns: maxColumns)
    }

    private mutating func write(_ scalar: Unicode.Scalar) {
        if column >= maxColumns {
            moveToNextLine()
        }
        if column < activeScalars.count {
            activeScalars[column] = scalar
        } else {
            if column > activeScalars.count {
                activeScalars.append(contentsOf: repeatElement(" ", count: column - activeScalars.count))
            }
            activeScalars.append(scalar)
        }
        column += 1
    }

    private mutating func moveToNextLine() {
        if activeRow < rows.count - 1 {
            moveCursor(toRow: activeRow + 1)
        } else {
            commitActiveRow()
            rows.append(TerminalLineVo(id: nextLineId, text: ""))
            nextLineId += 1
            activeRow = rows.count - 1
            activeScalars = []
        }
        column = 0
        if rows.count > maxLines + trimSlack {
            commitActiveRow()
            let dropCount = rows.count - maxLines
            rows.removeFirst(dropCount)
            activeRow = max(0, activeRow - dropCount)
            activeScalars = Array(rows[activeRow].text.unicodeScalars)
        }
    }

    private mutating func moveCursor(toRow row: Int) {
        let target = min(max(0, row), rows.count - 1)
        guard target != activeRow else { return }
        commitActiveRow()
        activeRow = target
        activeScalars = Array(rows[target].text.unicodeScalars)
    }

    private mutating func commitActiveRow() {
        rows[activeRow] = TerminalLineVo(
            id: rows[activeRow].id,
            text: String(String.UnicodeScalarView(activeScalars))
        )
    }

    private mutating func applyControlSequence(parameters: String, final: Unicode.Scalar) {
        let firstParameter = parameters.split(separator: ";", omittingEmptySubsequences: false).first.flatMap { Int($0) }
        let count = max(1, firstParameter ?? 1)
        let mode = firstParameter ?? 0

        switch final {
        case "A": moveCursor(toRow: activeRow - count)
        case "B": moveCursor(toRow: activeRow + count)
        case "C": column = min(maxColumns - 1, column + count)
        case "D": column = max(0, column - count)
        case "G": column = min(maxColumns - 1, count - 1)
        case "K":
            switch mode {
            case 0:
                if column < activeScalars.count {
                    activeScalars.removeSubrange(column...)
                }
            case 1:
                let end = min(column + 1, activeScalars.count)
                activeScalars.replaceSubrange(0..<end, with: repeatElement(" ", count: end))
            default:
                activeScalars.removeAll(keepingCapacity: true)
            }
        case "J":
            // Only "erase below" is honored; clearing the whole screen would wipe the scrollback the user reads.
            if mode == 0 {
                if column < activeScalars.count {
                    activeScalars.removeSubrange(column...)
                }
                if activeRow < rows.count - 1 {
                    rows.removeSubrange((activeRow + 1)...)
                }
            }
        default:
            break
        }
    }
}
