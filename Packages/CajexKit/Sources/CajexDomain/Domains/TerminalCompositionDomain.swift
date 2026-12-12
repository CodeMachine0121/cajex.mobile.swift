import Foundation

/// The text an input method (Zhuyin, Pinyin, Kana…) is still composing on the terminal: the pre-edit shown to the
/// user, not yet sent to the Agent. Only a commit reaches the PTY; editing the pre-edit never does.
///
/// Offsets are UTF-16 code units, as `UITextInput` counts them.
public struct TerminalCompositionDomain: Equatable, Sendable {
    public let markedText: String
    public let selectedLocation: Int
    public let selectedLength: Int

    /// The selection is clamped into the marked text and widened to whole characters, so a delete never splits a
    /// surrogate pair or a combining sequence.
    public init(markedText: String, selectedLocation: Int, selectedLength: Int = 0) {
        let text = markedText as NSString
        let start = min(max(selectedLocation, 0), text.length)
        let end = min(max(start + selectedLength, start), text.length)
        let range = start == end
            ? NSRange(location: start < text.length ? text.rangeOfComposedCharacterSequence(at: start).location : start, length: 0)
            : text.rangeOfComposedCharacterSequences(for: NSRange(location: start, length: end - start))
        self.markedText = markedText
        self.selectedLocation = range.location
        self.selectedLength = range.length
    }

    /// Whether anything is being composed; an empty pre-edit means the input method has nothing pending.
    public var isComposing: Bool {
        !markedText.isEmpty
    }

    /// Backspace while composing: removes the selection, or the character before the caret, from the pre-edit.
    /// With the caret at the start there is nothing to remove and the pre-edit is unchanged.
    /// Nothing is sent to the PTY either way; the result is not composing once the pre-edit is empty.
    public func deletingBackward() -> TerminalCompositionDomain {
        let text = markedText as NSString
        let removed: NSRange
        if selectedLength > 0 {
            removed = NSRange(location: selectedLocation, length: selectedLength)
        } else if selectedLocation > 0 {
            removed = text.rangeOfComposedCharacterSequence(at: selectedLocation - 1)
        } else {
            return self
        }
        return TerminalCompositionDomain(
            markedText: text.replacingCharacters(in: removed, with: ""),
            selectedLocation: removed.location
        )
    }
}
