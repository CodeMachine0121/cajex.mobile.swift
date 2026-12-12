import SwiftUI

/// Cajex dark terminal color palette aligned with `cajex/tui/canvas/styles.go` and the approved mobile redesign.
public struct CajexPalette: Sendable {
    public let canvas = Color(red: 11 / 255, green: 18 / 255, blue: 32 / 255)
    public let surface = Color(red: 19 / 255, green: 29 / 255, blue: 49 / 255)
    public let surfaceElevated = Color(red: 26 / 255, green: 38 / 255, blue: 62 / 255)
    public let barBackground = Color(red: 20 / 255, green: 30 / 255, blue: 48 / 255)
    public let terminal = Color(red: 7 / 255, green: 12 / 255, blue: 23 / 255)
    public let inputBackground = Color(red: 14 / 255, green: 23 / 255, blue: 41 / 255)
    public let pillNeutral = Color(red: 148 / 255, green: 163 / 255, blue: 184 / 255).opacity(0.14)

    public let borderHairline = Color(red: 148 / 255, green: 163 / 255, blue: 184 / 255).opacity(0.18)
    public let borderStrong = Color(red: 148 / 255, green: 163 / 255, blue: 184 / 255).opacity(0.30)

    public let textPrimary = Color(red: 241 / 255, green: 245 / 255, blue: 249 / 255)
    public let textSecondary = Color(red: 148 / 255, green: 163 / 255, blue: 184 / 255)
    public let textMuted = Color(red: 100 / 255, green: 116 / 255, blue: 139 / 255)

    public let amber = Color(red: 245 / 255, green: 158 / 255, blue: 11 / 255)
    public let amberSoft = Color(red: 245 / 255, green: 158 / 255, blue: 11 / 255).opacity(0.16)
    public let amberBorder = Color(red: 245 / 255, green: 158 / 255, blue: 11 / 255).opacity(0.38)
    public let onAmber = Color(red: 11 / 255, green: 18 / 255, blue: 32 / 255)

    public let emerald = Color(red: 16 / 255, green: 185 / 255, blue: 129 / 255)
    public let emeraldSoft = Color(red: 16 / 255, green: 185 / 255, blue: 129 / 255).opacity(0.16)
    public let emeraldBorder = Color(red: 16 / 255, green: 185 / 255, blue: 129 / 255).opacity(0.36)

    public let cyan = Color(red: 56 / 255, green: 189 / 255, blue: 248 / 255)
    public let cyanSoft = Color(red: 56 / 255, green: 189 / 255, blue: 248 / 255).opacity(0.15)
    public let cyanBorder = Color(red: 56 / 255, green: 189 / 255, blue: 248 / 255).opacity(0.36)

    public let rose = Color(red: 244 / 255, green: 63 / 255, blue: 94 / 255)
    public let roseSoft = Color(red: 244 / 255, green: 63 / 255, blue: 94 / 255).opacity(0.16)
    public let roseBorder = Color(red: 244 / 255, green: 63 / 255, blue: 94 / 255).opacity(0.38)

    public let violet = Color(red: 196 / 255, green: 181 / 255, blue: 253 / 255)
    public let violetSoft = Color(red: 196 / 255, green: 181 / 255, blue: 253 / 255).opacity(0.16)
    public let violetBorder = Color(red: 196 / 255, green: 181 / 255, blue: 253 / 255).opacity(0.38)

    public let diffAddSoft = Color(red: 15 / 255, green: 58 / 255, blue: 44 / 255)
    public let diffAddText = Color(red: 134 / 255, green: 239 / 255, blue: 172 / 255)
    public let diffRemSoft = Color(red: 58 / 255, green: 22 / 255, blue: 33 / 255)
    public let diffRemText = Color(red: 253 / 255, green: 164 / 255, blue: 175 / 255)
    public let diffFold = Color(red: 23 / 255, green: 32 / 255, blue: 51 / 255)

    public init() {}
}
