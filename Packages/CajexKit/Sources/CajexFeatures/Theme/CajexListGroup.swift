import SwiftUI

/// Inset grouped list container: one rounded surface holding rows separated by hairlines.
/// Rows are passed in order; a hairline is drawn between consecutive rows.
struct CajexListGroup<Content: View>: View {
    private let header: String?
    private let trailingHeader: AnyView?
    private let content: Content
    private let palette = CajexPalette()

    init(_ header: String? = nil, @ViewBuilder content: () -> Content) {
        self.header = header
        self.trailingHeader = nil
        self.content = content()
    }

    init<Trailing: View>(
        _ header: String?,
        @ViewBuilder trailing: () -> Trailing,
        @ViewBuilder content: () -> Content
    ) {
        self.header = header
        self.trailingHeader = AnyView(trailing())
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if header != nil || trailingHeader != nil {
                HStack {
                    if let header {
                        Text(header)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(palette.textMuted)
                    }
                    Spacer()
                    trailingHeader
                }
                .padding(.horizontal, 4)
            }

            VStack(spacing: 0) {
                content
            }
            .background(palette.surface)
            .overlay {
                RoundedRectangle(cornerRadius: 16)
                    .stroke(palette.borderHairline, lineWidth: 1)
            }
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
    }
}

/// Hairline between two rows of a `CajexListGroup`, inset to the row's text edge.
struct CajexRowDivider: View {
    var leadingInset: CGFloat = 36
    private let palette = CajexPalette()

    var body: some View {
        Rectangle()
            .fill(palette.borderHairline)
            .frame(height: 1)
            .padding(.leading, leadingInset)
    }
}

/// Circular "•••" trigger used for a row's secondary actions menu.
struct CajexOverflowLabel: View {
    private let palette = CajexPalette()

    var body: some View {
        Image(systemName: "ellipsis")
            .font(.subheadline.weight(.bold))
            .foregroundStyle(palette.textSecondary)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }
}
