import Foundation
import CajexDomain

/// Pure stateless technical utility that strips ANSI/VT terminal control sequences from PTY byte streams
/// so agent output is readable on mobile screens without raw escape codes.
public struct TerminalTextSanitizer: ITerminalTextSanitizer {
    public init() {}

    public func sanitize(_ raw: String) -> String {
        var result = ""
        result.reserveCapacity(raw.count)

        var iterator = raw.unicodeScalars.makeIterator()
        while let scalar = iterator.next() {
            if scalar == "\u{001B}" {
                guard let next = iterator.next() else { break }
                if next == "[" {
                    // CSI sequence: ESC [ ... final byte in 0x40...0x7E
                    while let csi = iterator.next() {
                        if csi.value >= 0x40 && csi.value <= 0x7E { break }
                    }
                } else if next == "]" {
                    // OSC sequence: ESC ] ... BEL or ST (ESC \)
                    var previousWasEsc = false
                    while let osc = iterator.next() {
                        if osc == "\u{0007}" { break }
                        if previousWasEsc && osc == "\\" { break }
                        previousWasEsc = (osc == "\u{001B}")
                    }
                }
                continue
            }
            // Keep printable characters, newline, and tab; drop stray control bytes.
            if scalar == "\n" || scalar == "\t" || scalar.value >= 0x20 {
                result.unicodeScalars.append(scalar)
            }
        }
        return result
    }
}
