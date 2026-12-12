import CoreGraphics

/// Where the input-method pre-edit overlay sits on the terminal: on the cursor cell, kept inside the visible area.
///
/// All rects are in the terminal scroll view's content coordinates, so `visibleRect` is its `bounds`.
public struct PreeditOverlayLayout: Equatable, Sendable {
    public let caretFrame: CGRect
    public let visibleRect: CGRect
    public let textSize: CGSize

    public init(caretFrame: CGRect, visibleRect: CGRect, textSize: CGSize) {
        self.caretFrame = caretFrame
        self.visibleRect = visibleRect
        self.textSize = textSize
    }

    /// At least one cell tall and wide. Starts at the cursor cell; slides left when the text would run past the right
    /// edge, and drops to the bottom row while the cursor row is scrolled out of view, so it is always on screen.
    public var frame: CGRect {
        let width = ceil(max(textSize.width, caretFrame.width))
        let height = ceil(max(textSize.height, caretFrame.height))
        let caretRowVisible = caretFrame.minY >= visibleRect.minY && caretFrame.maxY <= visibleRect.maxY
        let y = caretRowVisible ? caretFrame.minY : visibleRect.maxY - height
        let x = max(visibleRect.minX, min(caretFrame.minX, visibleRect.maxX - width))
        return CGRect(x: x, y: y, width: width, height: height)
    }
}
