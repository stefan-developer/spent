import SwiftUI

// Design tokens from the web app (src/index.css). The app is dark-only.

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xff) / 255,
                  green: Double((hex >> 8) & 0xff) / 255,
                  blue: Double(hex & 0xff) / 255)
    }
}

extension ShapeStyle where Self == Color {
    /// The brand accent: iOS system green (#30d158 in dark mode), and it follows Increase Contrast.
    /// The one place to change the app's color (AccentColor in Assets is the same green).
    static var brand: Color { .green }
    /// Text on the brand accent.
    static var onBrand: Color { Color(hex: 0x04210d) }
    /// Card background.
    static var surface: Color { Color(hex: 0x17171a) }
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
    var color: Color {
        switch self {
        case .blue: Color(hex: 0x3987e5)
        case .orange: Color(hex: 0xd95926)
        case .aqua: Color(hex: 0x199e70)
        case .yellow: Color(hex: 0xc98500)
        case .magenta: Color(hex: 0xd55181)
        case .green: Color(hex: 0x008300)
        case .violet: Color(hex: 0x9085e9)
        case .red: Color(hex: 0xe66767)
        case .gray: Color(hex: 0x898781)
        }
    }
}

/// A rounded card on the black background, like the web's `.card`.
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
