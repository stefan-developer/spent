import SwiftUI

/// A pill-shaped choice: a ring in its tint when selected.
struct Chip: View {
    let title: String
    var systemImage: String?
    /// A category's emoji or glyph key, drawn in the tint.
    var categoryIcon: String?
    let selected: Bool
    var tint: Color = .brand
    var compact = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage { Image(systemName: systemImage).font(.footnote) }
                if let categoryIcon { CategoryIcon(icon: categoryIcon, color: tint, size: 14) }
                Text(title)
            }
            .font(compact ? .footnote.weight(.medium) : .subheadline.weight(.medium))
            .foregroundStyle(selected ? .white : .ink2)
            .padding(.horizontal, compact ? 14 : 16)
            .padding(.vertical, 8)
            .background(selected ? tint.opacity(0.18) : .white.opacity(0.06), in: .capsule)
            .overlay {
                if selected { Capsule().strokeBorder(tint, lineWidth: 1.5) }
            }
        }
        .buttonStyle(.plain)
        .lineLimit(1)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A row of chips that scrolls sideways, edge to edge.
struct ChipRow<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) { content }
                .padding(.horizontal, 16)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -16)
    }
}
