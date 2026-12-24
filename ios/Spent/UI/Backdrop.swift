import SwiftUI

/// Black with a soft light at the top, so the glass and the cards have something to pick up.
/// The light says what the screen is about: the brand, a category's color, or red over budget.
struct Backdrop: View {
    var color: Color = .brand

    var body: some View {
        ZStack(alignment: .top) {
            Color.black
            EllipticalGradient(stops: [
                .init(color: color.opacity(0.30), location: 0),
                .init(color: color.opacity(0.135), location: 0.4),
                .init(color: color.opacity(0), location: 1),
            ], center: .top, startRadiusFraction: 0, endRadiusFraction: 1)
            .frame(height: 560)
        }
        .ignoresSafeArea()
    }
}
