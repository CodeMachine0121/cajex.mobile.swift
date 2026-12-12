#if os(iOS)
import UIKit
import SwiftTerm
import CajexDomain

/// SwiftTerm's terminal view, restricted to what a remote viewer of a shared PTY may send.
///
/// - Replies the emulator generates by itself (device-attribute and cursor-position reports, focus events…) are dropped.
///   The Daemon replays old output on every connect, so answering the queries in it would type stale escape
///   sequences into the Agent; a desktop viewer of the same Agent answers live queries anyway.
/// - The keyboard only comes up while the Agent can take input.
/// - Input-method composition (Zhuyin, Pinyin, Kana…) is shown as a pre-edit overlay on the cursor cell. Nothing
///   reaches the PTY until the input method commits; then SwiftTerm sends exactly the committed text, once.
final class CajexTerminalView: TerminalView {
    var acceptsInput = true {
        didSet {
            if !acceptsInput && isFirstResponder {
                _ = resignFirstResponder()
            }
        }
    }

    /// Colors of the pre-edit overlay.
    var preeditPalette = CajexPalette() {
        didSet { shownPreedit = nil }
    }

    // SwiftTerm keeps the marked text in its `UITextInput` conformance, whose `setMarkedText` / `unmarkText` /
    // `caretRect` / `firstRect` are `public` but not `open`, so a subclass in another module cannot override them
    // (nor shadow their Objective-C selectors). The overlay therefore follows the public `markedTextRange` and
    // `caretFrame` once per frame while the terminal has the keyboard; the display link only runs then.
    private lazy var preeditLabel: UILabel = {
        let label = UILabel()
        label.isOpaque = true
        label.isHidden = true
        label.isUserInteractionEnabled = false
        return label
    }()
    private var shownPreedit: (text: String, fontSize: CGFloat)?
    private var preeditDisplayLink: CADisplayLink?

    override var canBecomeFirstResponder: Bool {
        acceptsInput && super.canBecomeFirstResponder
    }

    override func becomeFirstResponder() -> Bool {
        let became = super.becomeFirstResponder()
        if became, preeditDisplayLink == nil {
            let target = PreeditDisplayLinkTarget(view: self)
            let link = CADisplayLink(target: target, selector: #selector(PreeditDisplayLinkTarget.tick))
            link.add(to: .main, forMode: .common)
            preeditDisplayLink = link
        }
        return became
    }

    /// An unconfirmed pre-edit is dropped rather than committed: input is not idempotent, so text the user never
    /// picked is not sent to the Agent just because the keyboard went away.
    override func resignFirstResponder() -> Bool {
        discardComposition()
        let resigned = super.resignFirstResponder()
        if resigned {
            stopFollowingPreedit()
        }
        return resigned
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            stopFollowingPreedit()
        }
    }

    override func send(source: Terminal, data: ArraySlice<UInt8>) {
        // Intentionally not forwarded: see the type documentation.
    }

    /// A commit (candidate picked, or the pre-edit confirmed by `unmarkText`) arrives here with the marked range set;
    /// SwiftTerm replaces the marked range and sends the committed text once.
    override func insertText(_ text: String) {
        super.insertText(text)
        refreshPreedit()
    }

    /// Backspace inside a pre-edit edits the pre-edit only. SwiftTerm would send one DEL per marked character to the
    /// PTY, erasing text the Agent already had, since the pre-edit was never sent.
    override func deleteBackward() {
        guard let composition = currentComposition() else {
            super.deleteBackward()
            return
        }
        let edited = composition.deletingBackward()
        if edited.isComposing {
            setMarkedText(
                edited.markedText,
                selectedRange: NSRange(location: edited.selectedLocation, length: edited.selectedLength)
            )
        } else {
            setMarkedText(nil, selectedRange: NSRange(location: 0, length: 0))
        }
        refreshPreedit()
    }

    /// Drops the pre-edit without sending anything (keyboard dismissed, terminal reset).
    func discardComposition() {
        if markedTextRange != nil {
            setMarkedText(nil, selectedRange: NSRange(location: 0, length: 0))
        }
        refreshPreedit()
    }

    private func currentComposition() -> TerminalCompositionDomain? {
        guard let marked = markedTextRange, let text = text(in: marked), !text.isEmpty else {
            return nil
        }
        guard let selected = selectedTextRange else {
            return TerminalCompositionDomain(markedText: text, selectedLocation: text.utf16.count)
        }
        return TerminalCompositionDomain(
            markedText: text,
            selectedLocation: offset(from: marked.start, to: selected.start),
            selectedLength: offset(from: selected.start, to: selected.end)
        )
    }

    private func stopFollowingPreedit() {
        preeditDisplayLink?.invalidate()
        preeditDisplayLink = nil
        refreshPreedit()
    }

    /// Shows the pre-edit on the cursor cell (or hides the overlay when nothing is being composed). Cheap when nothing
    /// changed: it runs on every frame while the keyboard is up.
    fileprivate func refreshPreedit() {
        guard isFirstResponder, let composition = currentComposition() else {
            if !preeditLabel.isHidden {
                preeditLabel.isHidden = true
                shownPreedit = nil
            }
            return
        }
        let label = preeditLabel
        let fontSize = font.pointSize
        if shownPreedit?.text != composition.markedText || shownPreedit?.fontSize != fontSize {
            label.backgroundColor = UIColor(preeditPalette.surfaceElevated)
            label.attributedText = NSAttributedString(string: composition.markedText, attributes: [
                .font: UIFont.monospacedSystemFont(ofSize: fontSize, weight: .regular),
                .foregroundColor: UIColor(preeditPalette.textPrimary),
                .underlineStyle: NSUnderlineStyle.single.rawValue,
                .underlineColor: UIColor(preeditPalette.amber),
            ])
            shownPreedit = (composition.markedText, fontSize)
        }
        let frame = PreeditOverlayLayout(
            caretFrame: caretFrame,
            // Minus the insets (safe area, keyboard) that cover the scroll view's edges.
            visibleRect: bounds.inset(by: adjustedContentInset),
            textSize: label.intrinsicContentSize
        ).frame
        if label.frame != frame {
            label.frame = frame
        }
        // SwiftTerm re-adds its caret view as the cursor moves; keep the overlay above it and the rendered cells.
        if subviews.last !== label {
            addSubview(label)
        }
        label.isHidden = false
    }
}

/// Display-link target that does not retain the terminal view (a display link retains its target).
@MainActor
private final class PreeditDisplayLinkTarget: NSObject {
    private weak var view: CajexTerminalView?

    init(view: CajexTerminalView) {
        self.view = view
    }

    @objc func tick() {
        view?.refreshPreedit()
    }
}
#endif
