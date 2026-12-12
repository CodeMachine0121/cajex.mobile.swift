import Foundation

/// A special key the phone's on-screen keyboard cannot type, offered by the terminal accessory bar.
public enum TerminalKeyVo: Equatable, Hashable, Sendable, CaseIterable {
    case escape
    case tab
    case enter
    case backspace
    case arrowUp
    case arrowDown
    case arrowRight
    case arrowLeft
}
