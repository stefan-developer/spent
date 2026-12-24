import SwiftUI

/// The app icon's ring, alive: how much of a limit is gone, with anything in the middle.
struct SpendRing<Center: View>: View {
    /// 1 = the whole limit; more than that stays a full ring.
    let fraction: Double
    var color: Color = .brand
    var width: CGFloat = 18
    @ViewBuilder var center: Center

    var body: some View {
        let shown = min(max(fraction, 0.012), 1) // a dot even when nothing is spent
        // one color when full, or a gradient's ends would meet in a seam; and in a bit too short for one
        let colors = fraction >= 1 || fraction < 0.06
            ? [color, color]
            : [color.mix(with: .black, by: 0.22), color, color.mix(with: .white, by: 0.22)]
        Circle()
            .stroke(color.opacity(0.16), lineWidth: width)
            .overlay {
                Circle()
                    .trim(from: 0, to: shown)
                    .stroke(AngularGradient(colors: colors, center: .center,
                                            startAngle: .zero, endAngle: .degrees(360 * shown)),
                            style: StrokeStyle(lineWidth: width, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .overlay { center.padding(width) } // the ring sets the size, not what's inside
            .padding(width / 2) // the stroke stays inside the frame
            .animation(.smooth(duration: 0.6), value: fraction)
    }
}
