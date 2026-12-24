import SwiftUI
import UIKit

/// The tab bar's icons, drawn from the app's own screens in two tones: the budget ring, the list
/// of entries, columns with the latest one lit, and sliders. Templates, so the bar tints them.
enum TabGlyph {
    static let ring = draw { c in
        let center = CGPoint(x: 14, y: 14), radius = 9.6, top = -Double.pi / 2
        c.setLineWidth(4.6)
        c.setLineCap(.round)
        c.setStrokeColor(UIColor.black.withAlphaComponent(dim).cgColor)
        c.addArc(center: center, radius: radius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
        c.strokePath()
        c.setStrokeColor(UIColor.black.cgColor)
        c.addArc(center: center, radius: radius, startAngle: top, endAngle: top + .pi * 1.5, clockwise: false)
        c.strokePath()
    }

    static let list = draw { _ in
        for (i, width) in [15.0, 10, 13].enumerated() {
            let y = 2.6 + Double(i) * 8.4
            fill(CGRect(x: 2, y: y, width: 6, height: 6), radius: 1.6)
            fill(CGRect(x: 11, y: y + 1.2, width: width, height: 3.6), radius: 1.8, alpha: dim)
        }
    }

    static let bars = draw { _ in
        for (i, height) in [10.5, 15.5, 22].enumerated() {
            fill(CGRect(x: 2.4 + Double(i) * 8.4, y: 25 - height, width: 6.4, height: height), radius: 2,
                 alpha: i == 2 ? 1 : dim)
        }
    }

    static let sliders = draw { c in
        for (x, y) in [(17.4, 8.2), (10.6, 19.8)] {
            fill(CGRect(x: 1.6, y: y - 1.8, width: 24.8, height: 3.6), radius: 1.8, alpha: dim)
            // a gap around the knob, so it doesn't melt into its track
            c.setBlendMode(.clear)
            c.fillEllipse(in: CGRect(x: x - 6.3, y: y - 6.3, width: 12.6, height: 12.6))
            c.setBlendMode(.normal)
            c.setFillColor(UIColor.black.cgColor)
            c.fillEllipse(in: CGRect(x: x - 4.8, y: y - 4.8, width: 9.6, height: 9.6))
        }
    }

    /// "+" for the prominent tab. The bar draws templates white there, so this one brings its color.
    static let plus: UIImage = {
        let bold = UIImage.SymbolConfiguration(pointSize: 22, weight: .bold)
        return UIImage(systemName: "plus", withConfiguration: bold)!
            .withTintColor(UIColor(Color.brand), renderingMode: .alwaysOriginal)
    }()

    /// The quieter of the two tones.
    private static let dim = 0.45

    private static func draw(_ body: (CGContext) -> Void) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 28, height: 28))
            .image { body($0.cgContext) }
            .withRenderingMode(.alwaysTemplate)
    }

    private static func fill(_ rect: CGRect, radius: CGFloat, alpha: Double = 1) {
        UIColor.black.withAlphaComponent(alpha).setFill()
        UIBezierPath(roundedRect: rect, cornerRadius: radius).fill()
    }
}
