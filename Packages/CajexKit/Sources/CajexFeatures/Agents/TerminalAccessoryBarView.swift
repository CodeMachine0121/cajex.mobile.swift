#if os(iOS)
import SwiftUI
import UIKit
import CajexDomain

/// The row above the keyboard with the keys a phone keyboard lacks: Esc, Tab, a sticky Ctrl, arrows and common symbols.
/// Arrow keys repeat while held, like a hardware keyboard.
final class TerminalAccessoryBarView: UIInputView {
    enum Action {
        case key(TerminalKeyVo)
        case text(String)
        case toggleControl
        case dismissKeyboard
    }

    private let onAction: (Action) -> Void
    private let palette: CajexPalette
    private let controlButton: UIButton
    private var repeatTimer: Timer?

    init(palette: CajexPalette, onAction: @escaping (Action) -> Void) {
        self.palette = palette
        self.onAction = onAction
        self.controlButton = UIButton(type: .system)
        super.init(frame: CGRect(x: 0, y: 0, width: 0, height: 44), inputViewStyle: .keyboard)
        allowsSelfSizing = true
        backgroundColor = UIColor(palette.surface)
        buildLayout()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: 44)
    }

    func setControlArmed(_ isArmed: Bool) {
        var configuration = controlButton.configuration
        configuration?.baseForegroundColor = isArmed ? UIColor(palette.onAmber) : UIColor(palette.textPrimary)
        configuration?.background.backgroundColor = isArmed ? UIColor(palette.amber) : UIColor(palette.surfaceElevated)
        controlButton.configuration = configuration
        controlButton.accessibilityValue = isArmed ? "已按住" : nil
    }

    private func buildLayout() {
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.spacing = 6
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false

        stack.addArrangedSubview(makeKey(title: "esc", accessibilityLabel: "Esc", action: .key(.escape)))
        stack.addArrangedSubview(makeKey(title: "tab", accessibilityLabel: "Tab", action: .key(.tab)))
        styleKey(controlButton, title: "ctrl", accessibilityLabel: "Ctrl")
        controlButton.addAction(UIAction { [weak self] _ in self?.onAction(.toggleControl) }, for: .touchUpInside)
        stack.addArrangedSubview(controlButton)
        stack.addArrangedSubview(makeRepeatingKey(symbol: "arrow.left", accessibilityLabel: "左", key: .arrowLeft))
        stack.addArrangedSubview(makeRepeatingKey(symbol: "arrow.up", accessibilityLabel: "上", key: .arrowUp))
        stack.addArrangedSubview(makeRepeatingKey(symbol: "arrow.down", accessibilityLabel: "下", key: .arrowDown))
        stack.addArrangedSubview(makeRepeatingKey(symbol: "arrow.right", accessibilityLabel: "右", key: .arrowRight))
        for symbol in ["|", "~", "-", "/"] {
            stack.addArrangedSubview(makeKey(title: symbol, accessibilityLabel: symbol, action: .text(symbol)))
        }

        let scrollView = UIScrollView()
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)

        let dismissButton = UIButton(type: .system)
        var dismissConfiguration = UIButton.Configuration.plain()
        dismissConfiguration.image = UIImage(systemName: "keyboard.chevron.compact.down")
        dismissConfiguration.baseForegroundColor = UIColor(palette.textSecondary)
        dismissButton.configuration = dismissConfiguration
        dismissButton.accessibilityLabel = "收起鍵盤"
        dismissButton.translatesAutoresizingMaskIntoConstraints = false
        dismissButton.addAction(UIAction { [weak self] _ in self?.onAction(.dismissKeyboard) }, for: .touchUpInside)

        let hairline = UIView()
        hairline.backgroundColor = UIColor(palette.borderHairline)
        hairline.translatesAutoresizingMaskIntoConstraints = false

        addSubview(scrollView)
        addSubview(dismissButton)
        addSubview(hairline)

        NSLayoutConstraint.activate([
            hairline.topAnchor.constraint(equalTo: topAnchor),
            hairline.leadingAnchor.constraint(equalTo: leadingAnchor),
            hairline.trailingAnchor.constraint(equalTo: trailingAnchor),
            hairline.heightAnchor.constraint(equalToConstant: 1),

            dismissButton.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor, constant: -4),
            dismissButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            dismissButton.widthAnchor.constraint(equalToConstant: 40),

            scrollView.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: dismissButton.leadingAnchor),
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),

            stack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 8),
            stack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -8),
            stack.centerYAnchor.constraint(equalTo: scrollView.frameLayoutGuide.centerYAnchor),
            stack.heightAnchor.constraint(equalToConstant: 32),
        ])
    }

    private func makeKey(title: String, accessibilityLabel: String, action: Action) -> UIButton {
        let button = UIButton(type: .system)
        styleKey(button, title: title, accessibilityLabel: accessibilityLabel)
        button.addAction(UIAction { [weak self] _ in self?.onAction(action) }, for: .touchUpInside)
        return button
    }

    private func makeRepeatingKey(symbol: String, accessibilityLabel: String, key: TerminalKeyVo) -> UIButton {
        let button = UIButton(type: .system)
        styleKey(button, title: nil, accessibilityLabel: accessibilityLabel)
        var configuration = button.configuration
        configuration?.image = UIImage(
            systemName: symbol,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
        )
        button.configuration = configuration
        button.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.onAction(.key(key))
            self.repeatTimer?.invalidate()
            // A held arrow starts repeating after a short delay, then fires ~12 times per second.
            self.repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
                        MainActor.assumeIsolated {
                            self?.onAction(.key(key))
                        }
                    }
                }
            }
        }, for: .touchDown)
        button.addAction(UIAction { [weak self] _ in
            self?.repeatTimer?.invalidate()
            self?.repeatTimer = nil
        }, for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit])
        return button
    }

    private func styleKey(_ button: UIButton, title: String?, accessibilityLabel: String) {
        var configuration = UIButton.Configuration.filled()
        if let title {
            var attributes = AttributeContainer()
            attributes.font = UIFont.monospacedSystemFont(ofSize: 14, weight: .semibold)
            configuration.attributedTitle = AttributedString(title, attributes: attributes)
        }
        configuration.baseForegroundColor = UIColor(palette.textPrimary)
        configuration.background.backgroundColor = UIColor(palette.surfaceElevated)
        configuration.background.strokeColor = UIColor(palette.borderHairline)
        configuration.background.strokeWidth = 1
        configuration.background.cornerRadius = 7
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 10, bottom: 4, trailing: 10)
        button.configuration = configuration
        button.accessibilityLabel = accessibilityLabel
        button.heightAnchor.constraint(equalToConstant: 32).isActive = true
        button.widthAnchor.constraint(greaterThanOrEqualToConstant: 40).isActive = true
    }
}
#endif
