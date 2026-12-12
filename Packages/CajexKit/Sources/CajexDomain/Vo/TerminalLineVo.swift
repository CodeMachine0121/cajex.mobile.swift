import Foundation

/// One rendered line of Agent terminal output.
/// `id` is stable for the lifetime of the line, so a list UI only re-renders lines whose text actually changed.
public struct TerminalLineVo: Identifiable, Equatable, Hashable, Sendable {
    public let id: Int
    public let text: String

    public init(id: Int, text: String) {
        self.id = id
        self.text = text
    }
}
