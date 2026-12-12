import SwiftUI

/// Compact semantic capsule badge used across Server Hub, Agents, Review, and Projects screens.
struct CajexPillView: View {
    let text: String
    let foreground: Color
    let background: Color
    let border: Color?
    let isMonospaced: Bool

    init(
        _ text: String,
        foreground: Color,
        background: Color,
        border: Color? = nil,
        isMonospaced: Bool = false
    ) {
        self.text = text
        self.foreground = foreground
        self.background = background
        self.border = border
        self.isMonospaced = isMonospaced
    }

    var body: some View {
        Text(text)
            .font(isMonospaced ? .caption2.monospaced().weight(.semibold) : .caption2.weight(.semibold))
            .foregroundStyle(foreground)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(background)
            .overlay {
                if let border {
                    Capsule().stroke(border, lineWidth: 1)
                }
            }
            .clipShape(Capsule())
            .lineLimit(1)
    }
}

/// Glowing status dot for live server, Tailscale, and streaming indicators.
struct CajexStatusDotView: View {
    let color: Color
    let size: CGFloat

    init(color: Color, size: CGFloat = 8) {
        self.color = color
        self.size = size
    }

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .overlay {
                Circle()
                    .stroke(color.opacity(0.28), lineWidth: 3)
            }
    }
}
