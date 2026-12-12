#if os(iOS)
import SwiftUI
import UIKit
import SwiftTerm
import CajexDomain

/// The Agent's PTY as a real terminal (SwiftTerm): colors, cursor addressing, the alternate screen and full-screen
/// redraws render as on a desktop terminal. Tapping it brings up the keyboard; whatever is typed goes to the Agent.
struct AgentTerminalView: UIViewRepresentable {
    let viewModel: AgentDetailViewModel
    let palette: CajexPalette
    /// Passed explicitly (though the view model holds them) so SwiftUI calls `updateUIView` when they change.
    let fontSize: Double
    let acceptsInput: Bool

    func makeCoordinator() -> AgentTerminalCoordinator {
        AgentTerminalCoordinator(viewModel: viewModel, palette: palette)
    }

    func makeUIView(context: Context) -> CajexTerminalView {
        context.coordinator.makeTerminalView()
    }

    func updateUIView(_ terminalView: CajexTerminalView, context: Context) {
        context.coordinator.update(terminalView)
    }

    static func dismantleUIView(_ terminalView: CajexTerminalView, coordinator: AgentTerminalCoordinator) {
        coordinator.dismantle(terminalView)
    }
}

/// Bridges SwiftTerm's view to `AgentDetailViewModel`: output events in, keystrokes / size / font changes out.
@MainActor
final class AgentTerminalCoordinator: NSObject {
    private let viewModel: AgentDetailViewModel
    private let palette: CajexPalette
    private var appliedFontSize: Double = 0
    private var pinchStartFontSize: Double = 0
    private weak var accessoryBar: TerminalAccessoryBarView?

    init(viewModel: AgentDetailViewModel, palette: CajexPalette) {
        self.viewModel = viewModel
        self.palette = palette
    }

    func makeTerminalView() -> CajexTerminalView {
        let terminalView = CajexTerminalView(
            frame: .zero,
            font: UIFont.monospacedSystemFont(ofSize: viewModel.fontSize, weight: .regular),
            options: TerminalOptions(scrollback: 10_000)
        )
        appliedFontSize = viewModel.fontSize
        terminalView.terminalDelegate = self
        terminalView.nativeBackgroundColor = UIColor(palette.terminal)
        terminalView.nativeForegroundColor = UIColor(palette.textPrimary)
        terminalView.caretColor = UIColor(palette.amber)
        terminalView.selectedTextBackgroundColor = UIColor(palette.cyan).withAlphaComponent(0.35)
        terminalView.installColors(ansiColors)
        terminalView.keyboardAppearance = .dark
        terminalView.optionAsMetaKey = true
        // Taps focus the terminal and drags scroll the scrollback; they are not sent to the program as mouse clicks.
        terminalView.allowMouseReporting = false
        terminalView.preeditPalette = palette

        let accessoryBar = TerminalAccessoryBarView(palette: palette) { [weak self, weak terminalView] action in
            guard let self, let terminalView else { return }
            switch action {
            case .key(let key):
                self.viewModel.press(key, applicationCursorKeys: terminalView.getTerminal().applicationCursor)
            case .text(let text):
                self.viewModel.type(text)
            case .toggleControl:
                self.viewModel.toggleControl()
            case .dismissKeyboard:
                _ = terminalView.resignFirstResponder()
            }
            self.accessoryBar?.setControlArmed(self.viewModel.isControlArmed)
        }
        terminalView.inputAccessoryView = accessoryBar
        self.accessoryBar = accessoryBar

        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
        terminalView.addGestureRecognizer(pinch)

        viewModel.attachTerminal { [weak terminalView] event in
            guard let terminalView else { return }
            switch event {
            case .reset:
                // The pre-edit was anchored to a screen that is gone; drop it rather than commit it into a new one.
                terminalView.discardComposition()
                terminalView.getTerminal().resetToInitialState()
            case .output(let bytes):
                terminalView.feed(byteArray: ArraySlice(bytes))
            }
        }
        return terminalView
    }

    func update(_ terminalView: CajexTerminalView) {
        terminalView.acceptsInput = viewModel.acceptsInput
        if viewModel.fontSize != appliedFontSize {
            appliedFontSize = viewModel.fontSize
            terminalView.font = UIFont.monospacedSystemFont(ofSize: viewModel.fontSize, weight: .regular)
        }
        reportSize(of: terminalView)
    }

    func dismantle(_ terminalView: CajexTerminalView) {
        viewModel.detachTerminal()
        terminalView.terminalDelegate = nil
    }

    @objc private func handlePinch(_ gesture: UIPinchGestureRecognizer) {
        switch gesture.state {
        case .began:
            pinchStartFontSize = viewModel.fontSize
        case .changed:
            // Half-point steps: every font change re-lays out the grid, so skip changes too small to see.
            let target = (pinchStartFontSize * gesture.scale * 2).rounded() / 2
            if target != viewModel.fontSize {
                viewModel.setFontSize(target)
            }
        default:
            break
        }
    }

    private func reportSize(of terminalView: TerminalView) {
        let terminal = terminalView.getTerminal()
        guard terminalView.bounds.width > 0, terminalView.bounds.height > 0 else { return }
        viewModel.terminalSizeChanged(TerminalSizeVo(columns: terminal.cols, rows: terminal.rows))
    }

    /// ANSI 16-color palette tuned to `CajexPalette` (normal 0-7, then bright 8-15).
    private var ansiColors: [SwiftTerm.Color] {
        let rgb: [(UInt16, UInt16, UInt16)] = [
            (0x1A, 0x26, 0x3E), (0xF4, 0x3F, 0x5E), (0x10, 0xB9, 0x81), (0xF5, 0x9E, 0x0B),
            (0x3B, 0x82, 0xF6), (0xC4, 0xB5, 0xFD), (0x38, 0xBD, 0xF8), (0xCB, 0xD5, 0xE1),
            (0x64, 0x74, 0x8B), (0xFB, 0x71, 0x85), (0x34, 0xD3, 0x99), (0xFB, 0xBF, 0x24),
            (0x60, 0xA5, 0xFA), (0xDD, 0xD6, 0xFE), (0x7D, 0xD3, 0xFC), (0xF1, 0xF5, 0xF9),
        ]
        return rgb.map { SwiftTerm.Color(red8: $0.0, green8: $0.1, blue8: $0.2) }
    }
}

extension AgentTerminalCoordinator: @preconcurrency TerminalViewDelegate {
    func send(source: TerminalView, data: ArraySlice<UInt8>) {
        viewModel.sendTyped(Data(data))
        accessoryBar?.setControlArmed(viewModel.isControlArmed)
    }

    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
        reportSize(of: source)
    }

    func clipboardCopy(source: TerminalView, content: Data) {
        // OSC 52 from the program (e.g. a "copy" command inside the Agent's TUI).
        if let text = String(data: content, encoding: .utf8) {
            UIPasteboard.general.string = text
        }
    }

    func requestOpenLink(source: TerminalView, link: String, params: [String: String]) {
        if let url = URL(string: link), let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" {
            UIApplication.shared.open(url)
        }
    }

    func setTerminalTitle(source: TerminalView, title: String) {}

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}

    func scrolled(source: TerminalView, position: Double) {}

    func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}
}
#endif
