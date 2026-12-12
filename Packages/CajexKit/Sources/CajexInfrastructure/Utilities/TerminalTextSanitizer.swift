import Foundation
import CajexDomain

/// Pure stateless technical utility that strips ANSI/VT terminal control sequences from PTY byte streams
/// so agent output is readable on mobile screens without raw escape codes.
///
/// Line-editing controls (`\r`, backspace, cursor movement, erase in line / display) are kept in a canonical
/// form so the output buffer can apply them; everything else (colors, OSC titles, private modes…) is removed.
public struct TerminalTextSanitizer: ITerminalTextSanitizer {
    /// An unterminated sequence longer than this is treated as garbage instead of being carried forever.
    private let maxCarriedBytes = 4_096

    public init() {}

    public func sanitize(_ raw: String) -> String {
        sanitizeStream(Data(raw.utf8)).text
    }

    public func sanitizeStream(_ bytes: Data) -> TerminalStreamChunkVo {
        let input = [UInt8](bytes)
        var output: [UInt8] = []
        output.reserveCapacity(input.count)

        // A multi-byte UTF-8 character cut at the end of the slice is carried to the next slice.
        var scanLimit = input.count
        var lookBack = input.count - 1
        while lookBack >= 0 && lookBack >= input.count - 4 && (input[lookBack] & 0xC0) == 0x80 {
            lookBack -= 1
        }
        if lookBack >= 0 && lookBack >= input.count - 4 {
            let lead = input[lookBack]
            let expectedLength = lead >= 0xF0 ? 4 : lead >= 0xE0 ? 3 : lead >= 0xC0 ? 2 : 1
            if input.count - lookBack < expectedLength {
                scanLimit = lookBack
            }
        }

        var index = 0
        var consumedEnd = scanLimit
        scan: while index < scanLimit {
            let byte = input[index]
            if byte == 0x1B {
                guard index + 1 < scanLimit else {
                    consumedEnd = index
                    break scan
                }
                let introducer = input[index + 1]
                switch introducer {
                case UInt8(ascii: "["):
                    var finalIndex = index + 2
                    while finalIndex < scanLimit && !(0x40...0x7E).contains(input[finalIndex]) {
                        finalIndex += 1
                    }
                    guard finalIndex < scanLimit else {
                        consumedEnd = index
                        break scan
                    }
                    let parameters = input[(index + 2)..<finalIndex]
                    let isPlainNumeric = parameters.allSatisfy { (0x30...0x39).contains($0) || $0 == UInt8(ascii: ";") }
                    if isPlainNumeric && "ABCDGKJ".utf8.contains(input[finalIndex]) {
                        output.append(contentsOf: input[index...finalIndex])
                    }
                    index = finalIndex + 1
                case UInt8(ascii: "]"), UInt8(ascii: "P"), UInt8(ascii: "_"), UInt8(ascii: "^"), UInt8(ascii: "X"):
                    // String sequences (OSC / DCS / APC / PM / SOS) end with BEL or ST (ESC \).
                    var cursor = index + 2
                    var terminatorEnd: Int?
                    while cursor < scanLimit {
                        if input[cursor] == 0x07 {
                            terminatorEnd = cursor + 1
                            break
                        }
                        if input[cursor] == 0x1B && cursor + 1 < scanLimit && input[cursor + 1] == UInt8(ascii: "\\") {
                            terminatorEnd = cursor + 2
                            break
                        }
                        cursor += 1
                    }
                    guard let terminatorEnd else {
                        consumedEnd = index
                        break scan
                    }
                    index = terminatorEnd
                case UInt8(ascii: "("), UInt8(ascii: ")"), UInt8(ascii: "*"), UInt8(ascii: "+"), UInt8(ascii: "#"):
                    // Character-set designation: ESC ( B and friends carry one more byte.
                    guard index + 2 < scanLimit else {
                        consumedEnd = index
                        break scan
                    }
                    index += 3
                default:
                    // Two-byte escapes such as ESC 7 / ESC 8 / ESC = / ESC M.
                    index += 2
                }
                continue
            }
            if byte < 0x20 || byte == 0x7F {
                if byte == 0x0A || byte == 0x0D || byte == 0x09 || byte == 0x08 {
                    output.append(byte)
                }
                index += 1
                continue
            }
            output.append(byte)
            index += 1
        }

        let carried = input[consumedEnd...]
        return TerminalStreamChunkVo(
            text: String(decoding: output, as: UTF8.self),
            unconsumedBytes: carried.count > maxCarriedBytes ? Data() : Data(carried)
        )
    }
}
