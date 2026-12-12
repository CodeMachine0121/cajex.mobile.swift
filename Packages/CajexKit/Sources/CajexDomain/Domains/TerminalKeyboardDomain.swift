import Foundation

/// The phone's terminal keyboard: turns accessory keys and typed text into the bytes a desktop terminal would send,
/// and holds the sticky Ctrl modifier from the accessory bar (armed by one tap, consumed by the next typed character).
public struct TerminalKeyboardDomain: Equatable, Sendable {
    public private(set) var isControlArmed: Bool

    public init(isControlArmed: Bool = false) {
        self.isControlArmed = isControlArmed
    }

    public mutating func toggleControl() {
        isControlArmed.toggle()
    }

    /// Bytes for an accessory key. Arrow keys follow the cursor-key mode the running program asked for
    /// (`ESC [ A` normally, `ESC O A` in application cursor mode). Ctrl does not combine with these keys and is released.
    public mutating func encode(key: TerminalKeyVo, applicationCursorKeys: Bool = false) -> Data {
        isControlArmed = false
        let arrowPrefix: [UInt8] = applicationCursorKeys ? [0x1B, 0x4F] : [0x1B, 0x5B]
        switch key {
        case .escape: return Data([0x1B])
        case .tab: return Data([0x09])
        case .enter: return Data([0x0D])
        case .backspace: return Data([0x7F])
        case .arrowUp: return Data(arrowPrefix + [0x41])
        case .arrowDown: return Data(arrowPrefix + [0x42])
        case .arrowRight: return Data(arrowPrefix + [0x43])
        case .arrowLeft: return Data(arrowPrefix + [0x44])
        }
    }

    /// Bytes typed on (or pasted into) the terminal, with the sticky Ctrl applied when it is armed.
    ///
    /// Ctrl applies to a single typed character only: letters and `@ [ \ ] ^ _ ?` / space map to their control codes,
    /// any other single character is sent unchanged, and the modifier is released either way. Multi-character input
    /// (a paste, an IME commit) passes through untouched and leaves the modifier armed for the next keystroke.
    public mutating func encode(typed bytes: Data) -> Data {
        guard isControlArmed,
              let text = String(data: bytes, encoding: .utf8),
              text.unicodeScalars.count == 1,
              let scalar = text.unicodeScalars.first
        else {
            return bytes
        }
        isControlArmed = false
        switch scalar.value {
        case 0x61...0x7A: return Data([UInt8(scalar.value - 0x60)])        // a-z → 0x01-0x1A
        case 0x40...0x5F: return Data([UInt8(scalar.value - 0x40)])        // @ A-Z [ \ ] ^ _ → 0x00-0x1F
        case 0x20: return Data([0x00])                                     // Ctrl+Space → NUL
        case 0x3F: return Data([0x7F])                                     // Ctrl+? → DEL
        default: return bytes
        }
    }
}
