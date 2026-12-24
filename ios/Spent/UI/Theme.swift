import SwiftUI

// Design tokens. They started as the web app's (src/index.css); the app is dark-only.

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xff) / 255,
                  green: Double((hex >> 8) & 0xff) / 255,
                  blue: Double(hex & 0xff) / 255)
    }
}

extension ShapeStyle where Self == Color {
    /// The brand accent, an emerald green. To change the app's color, change it here, in
    /// AccentColor in Assets (system controls) and in the app icon.
    static var brand: Color { Color(hex: 0x38c789) }
    /// Text on the brand accent.
    static var onBrand: Color { Color(hex: 0x04210d) }
    /// Card background: a veil of white, so the light of a screen's Backdrop comes through.
    static var surface: Color { .white.opacity(0.085) }
    static var surface2: Color { Color(hex: 0x232327) }
    /// Secondary text.
    static var ink2: Color { Color(hex: 0xa1a1aa) }
    /// Tertiary text.
    static var ink3: Color { Color(hex: 0x71717a) }
    static var danger: Color { Color(hex: 0xff375f) }
    static var warn: Color { Color(hex: 0xff9f0a) }
    /// Spending less than before reads as good: the brand green.
    static var good: Color { .brand }
}

extension ColorSlot {
    /// Picked together: next to each other they stay apart for color-blind eyes too, on dark cards.
    var color: Color {
        switch self {
        case .blue: Color(hex: 0x338ced)
        case .orange: Color(hex: 0xe76624)
        case .aqua: Color(hex: 0x00a888)
        case .yellow: Color(hex: 0xd28e05)
        case .magenta: Color(hex: 0xe24d8b)
        case .green: Color(hex: 0x0aac23)
        case .violet: Color(hex: 0x9887ef)
        case .red: Color(hex: 0xeb6263)
        case .gray: Color(hex: 0x898781)
        }
    }
}

/// A rounded card on a Backdrop, like the web's `.card`.
struct CardModifier: ViewModifier {
    var padding: CGFloat = 20

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.surface, in: .rect(cornerRadius: 24))
    }
}

extension View {
    func card(padding: CGFloat = 20) -> some View { modifier(CardModifier(padding: padding)) }
}
