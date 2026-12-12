#if os(iOS)
import UIKit
import SwiftTerm

/// SwiftTerm's terminal view, restricted to what a remote viewer of a shared PTY may send.
///
/// - Replies the emulator generates by itself (device-attribute and cursor-position reports, focus events…) are dropped.
///   The Daemon replays old output on every connect, so answering the queries in it would type stale escape
///   sequences into the Agent; a desktop viewer of the same Agent answers live queries anyway.
/// - The keyboard only comes up while the Agent can take input.
final class CajexTerminalView: TerminalView {
    var acceptsInput = true {
        didSet {
            if !acceptsInput && isFirstResponder {
                _ = resignFirstResponder()
            }
        }
    }

    override var canBecomeFirstResponder: Bool {
        acceptsInput && super.canBecomeFirstResponder
    }

    override func send(source: Terminal, data: ArraySlice<UInt8>) {
        // Intentionally not forwarded: see the type documentation.
    }
}
#endif
