import Charts
import SwiftUI

/// One column of a TrendChart.
struct TrendPoint: Identifiable {
    /// Position from the left.
    let id: Int
    /// Under the column; "" leaves it unlabelled.
    let label: String
    /// In the bubble a tap shows.
    let name: String
    let total: Int
    let current: Bool
}

/// Columns over time (src/components/TrendColumns.tsx). By default the current column is in
/// the full hue and the rest in a lighter step of it (now vs. before); `flat` paints them
/// all in the hue, for spreads where no column is the point (a category's days or months).
/// Tapping a column shows its name and amount. Up to ~31 columns.
struct TrendChart: View {
    let data: [TrendPoint]
    var hue: Color = .brand
    var flat = false

    @State private var picked: Int?

    private var selected: Int? { picked.flatMap { $0 < data.count ? $0 : nil } }
    private var dense: Bool { data.count > 12 }

    var body: some View {
        let top = Self.niceCeil(Double(data.map(\.total).max() ?? 0))
        Chart(data) { d in
            BarMark(x: .value("Period", String(d.id)),
                    y: .value("Iznos", d.total),
                    width: data.count <= 8 ? .fixed(22) : .ratio(0.64))
                .cornerRadius(dense ? 2 : 4)
                .foregroundStyle(color(d))
                .annotation(position: .top, spacing: 4) {
                    if d.current && d.total > 0 && !dense {
                        Text(Fmt.compact(d.total))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.ink2)
                    }
                }
                .accessibilityLabel(d.name)
                .accessibilityValue(Fmt.din(d.total))
        }
        .chartYScale(domain: 0...top)
        .chartYAxis {
            AxisMarks(position: .trailing, values: [top / 2, top]) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 1))
                    .foregroundStyle(.white.opacity(0.08))
                AxisValueLabel {
                    if let v = value.as(Double.self) { Text(Fmt.tick(v)) }
                }
                .font(.system(size: 10))
                .foregroundStyle(.ink3)
            }
            AxisMarks(values: [0]) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 1))
                    .foregroundStyle(.white.opacity(0.14))
            }
        }
        .chartXAxis {
            AxisMarks(values: data.map { String($0.id) }) { value in
                let point = value.as(String.self).flatMap(Int.init).flatMap { $0 < data.count ? data[$0] : nil }
                AxisValueLabel(collisionResolution: .disabled) {
                    Text(point?.label ?? "")
                }
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(point?.current == true ? .ink2 : .ink3)
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geo in
                let plot = proxy.plotFrame.map { geo[$0] } ?? .zero
                Rectangle()
                    .fill(.clear)
                    .contentShape(.rect)
                    .onTapGesture { location in
                        guard let id = proxy.value(atX: location.x - plot.minX, as: String.self),
                              let i = Int(id) else { return }
                        picked = selected == i ? nil : i
                    }
                if let i = selected, let x = proxy.position(forX: String(i)) {
                    // leans inward near the edges so it stays inside the card
                    let lean = (Double(i) + 0.5) / Double(data.count)
                    ZStack(alignment: .topLeading) {
                        Color.clear
                        bubble(data[i])
                            .alignmentGuide(.leading) { d in d.width * lean - (plot.minX + x) }
                    }
                    .allowsHitTesting(false)
                }
            }
        }
        .frame(height: 172)
        .animation(.smooth(duration: 0.5), value: data.map(\.total))
        .sensoryFeedback(.selection, trigger: selected)
    }

    private func color(_ d: TrendPoint) -> Color {
        if flat { return selected != nil && selected != d.id ? hue.opacity(0.4) : hue }
        if d.current { return hue }
        return hue.opacity(selected == d.id ? 0.55 : 0.32)
    }

    private func bubble(_ d: TrendPoint) -> some View {
        Text("\(d.name) — \(Text(Fmt.din(d.total)).fontWeight(.semibold))")
            .font(.caption.weight(.medium))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .glassEffect(.regular, in: .capsule)
            .transition(.scale(scale: 0.85).combined(with: .opacity))
    }

    /// A round axis top above v: 1, 2, 2.5, 5 or 10 times a power of ten.
    static func niceCeil(_ v: Double) -> Double {
        guard v > 0 else { return 1000 }
        let p = pow(10, floor(log10(v)))
        let n = v / p
        let m: Double = n <= 1 ? 1 : n <= 2 ? 2 : n <= 2.5 ? 2.5 : n <= 5 ? 5 : 10
        return m * p
    }
}
