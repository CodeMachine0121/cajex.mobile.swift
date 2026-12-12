import Foundation

/// Result of sanitizing one slice of a raw PTY byte stream.
/// `unconsumedBytes` holds a trailing incomplete UTF-8 sequence or escape sequence that must be
/// prepended to the next slice, so characters and control sequences split across frames are never corrupted.
public struct TerminalStreamChunkVo: Equatable, Sendable {
    public let text: String
    public let unconsumedBytes: Data

    public init(text: String, unconsumedBytes: Data) {
        self.text = text
        self.unconsumedBytes = unconsumedBytes
    }
}
