import SwiftUI
import UIKit

/// A category's icon: the emoji itself, or, for the web's glyph keys (older data and
/// backups), the closest SF Symbol tinted in the category color.
struct CategoryIcon: View {
    let icon: String
    let color: Color
    var size: CGFloat = 20

    var body: some View {
        if let symbol = Self.symbol(for: icon) {
            Image(systemName: symbol)
                .font(.system(size: size * 0.82, weight: .semibold))
                .foregroundStyle(color)
        } else {
            Text(icon).font(.system(size: size))
        }
    }

    static func symbol(for icon: String) -> String? {
        guard let name = glyphs[icon] else { return nil }
        return UIImage(systemName: name) != nil ? name : "tag.fill"
    }

    /// src/lib/glyphs.ts keys → SF Symbols.
    private static let glyphs: [String: String] = [
        "shopping-cart": "cart.fill",
        "shopping-basket": "basket.fill",
        "utensils": "fork.knife",
        "pizza": "takeoutbag.and.cup.and.straw.fill",
        "coffee": "cup.and.saucer.fill",
        "beer": "mug.fill",
        "wine": "wineglass.fill",
        "cake": "birthday.cake.fill",
        "bus": "bus.fill",
        "car": "car.fill",
        "bike": "bicycle",
        "plane": "airplane",
        "train": "tram.fill",
        "fuel": "fuelpump.fill",
        "ship": "ferry.fill",
        "ticket": "ticket.fill",
        "house": "house.fill",
        "lightbulb": "lightbulb.fill",
        "droplets": "drop.fill",
        "flame": "flame.fill",
        "wifi": "wifi",
        "wrench": "wrench.fill",
        "receipt": "receipt.fill",
        "package": "shippingbox.fill",
        "pill": "pills.fill",
        "heart-pulse": "waveform.path.ecg",
        "stethoscope": "stethoscope",
        "syringe": "syringe.fill",
        "dumbbell": "dumbbell.fill",
        "medal": "medal.fill",
        "trophy": "trophy.fill",
        "activity": "figure.run",
        "shirt": "tshirt.fill",
        "shopping-bag": "bag.fill",
        "glasses": "eyeglasses",
        "watch": "applewatch",
        "gem": "diamond.fill",
        "scissors": "scissors",
        "spray-can": "bubbles.and.sparkles.fill",
        "sparkles": "sparkles",
        "gift": "gift.fill",
        "gamepad": "gamecontroller.fill",
        "clapperboard": "movieclapper.fill",
        "music": "music.note",
        "book": "book.fill",
        "graduation-cap": "graduationcap.fill",
        "palette": "paintpalette.fill",
        "party-popper": "party.popper.fill",
        "smartphone": "iphone",
        "laptop": "laptopcomputer",
        "headphones": "headphones",
        "tv": "tv.fill",
        "camera": "camera.fill",
        "printer": "printer.fill",
        "battery": "battery.100percent.bolt",
        "plug": "powerplug.fill",
        "dog": "dog.fill",
        "cat": "cat.fill",
        "tag": "tag.fill",
        "baby": "stroller.fill",
        "heart": "heart.fill",
        "banknote": "banknote.fill",
        "credit-card": "creditcard.fill",
        "landmark": "building.columns.fill",
    ]
}

/// The icon on a rounded square in the category's color, strong enough for dark emoji (🛒) to stand out.
struct CategoryTile: View {
    let icon: String
    let color: ColorSlot
    var size: CGFloat = 36

    var body: some View {
        CategoryIcon(icon: icon, color: color.color, size: size * 0.56)
            .frame(width: size, height: size)
            .background(LinearGradient(colors: [color.color.opacity(0.42), color.color.opacity(0.24)],
                                       startPoint: .top, endPoint: .bottom),
                        in: .rect(cornerRadius: size * 0.3))
    }
}
