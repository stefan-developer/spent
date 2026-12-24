import AppIntents
import SwiftUI
import WidgetKit

/// "Potrošnja": the running period's total and budget, on the Home Screen (small, medium)
/// and the Lock Screen (circle, rectangle, inline).
struct SpendWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SpentSpend", provider: SpendProvider()) { entry in
            SpendWidgetView(snapshot: entry.snapshot)
        }
        .configurationDisplayName("Potrošnja")
        .description("Koliko je potrošeno u ovom mesecu ili od plate, i koliko je ostalo od budžeta.")
        .supportedFamilies([.systemSmall, .systemMedium,
                            .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct SpendWidgetView: View {
    let snapshot: SpendSnapshot
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if !snapshot.available {
                UnavailableView(family: family)
            } else {
                switch family {
                case .systemMedium: MediumView(s: snapshot)
                case .accessoryCircular: CircularView(s: snapshot)
                case .accessoryRectangular: RectangularView(s: snapshot)
                case .accessoryInline: InlineView(s: snapshot)
                default: SmallView(s: snapshot)
                }
            }
        }
        // The app is always dark; without this, light mode draws `.primary` black on black.
        .environment(\.colorScheme, .dark)
        .containerBackground(for: .widget) {
            // the app's Backdrop, at widget size
            Color.black.overlay {
                EllipticalGradient(colors: [.brand.opacity(0.28), .brand.opacity(0)], center: .top,
                                   startRadiusFraction: 0, endRadiusFraction: 0.9)
            }
        }
    }
}

// MARK: - Home Screen

/// Title, the total, and the budget (or what's next) along the bottom.
private struct SmallView: View {
    let s: SpendSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                Text(s.title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.ink2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75) // "Novembarska plata" beside the +
                Spacer(minLength: 4)
                AddButton()
            }
            Spacer(minLength: 4)
            Total(amount: s.total, size: 30)
            Spacer(minLength: 6)
            Footer(s: s)
        }
    }
}

/// The small widget's content beside the three biggest categories.
private struct MediumView: View {
    let s: SpendSnapshot

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                Text(s.title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.ink2)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Total(amount: s.total, size: 32)
                Spacer(minLength: 6)
                Footer(s: s)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Najviše")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.ink3)
                    Spacer()
                    AddButton()
                }
                if s.top.isEmpty {
                    Spacer()
                    Text("Još nema troškova")
                        .font(.caption)
                        .foregroundStyle(.ink3)
                    Spacer()
                } else {
                    ForEach(s.top) { slice in
                        SliceRow(slice: slice, max: s.top.first?.total ?? 1)
                    }
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct Total: View {
    let amount: Int
    let size: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Fmt.num(amount))
                .font(.system(size: size, weight: .bold, design: .rounded))
                .monospacedDigit()
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .privacySensitive()
                .widgetAccentable()
            Text("din")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.ink3)
        }
    }
}

/// The budget bar when there's a budget; else payday or the change since last period.
private struct Footer: View {
    let s: SpendSnapshot

    var body: some View {
        if let share = s.budgetShare, let budget = s.budget {
            VStack(alignment: .leading, spacing: 5) {
                Bar(share: share, tint: share > 1 ? .danger : .brand)
                Text(share > 1 ? "Preko za \(Fmt.num(s.total - budget))" : "Ostalo \(Fmt.num(budget - s.total))")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(share > 1 ? .danger : .ink2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .privacySensitive()
            }
        } else if let days = s.daysToPayday {
            Label(days == 1 ? "plata sutra" : "plata za \(Fmt.days(days))", systemImage: "banknote")
                .font(.caption2.weight(.medium))
                .foregroundStyle(.ink2)
        } else if let diff = s.difference {
            Label("\(Fmt.num(abs(diff))) \(diff > 0 ? "više" : "manje")",
                  systemImage: diff > 0 ? "arrow.up.right" : "arrow.down.right")
                .font(.caption2.weight(.medium))
                .foregroundStyle(diff > 0 ? .warn : .good)
                .lineLimit(1)
                .privacySensitive()
        }
    }
}

private struct SliceRow: View {
    let slice: SpendSnapshot.Slice
    let max: Int

    var body: some View {
        HStack(spacing: 8) {
            CategoryTile(icon: slice.icon, color: slice.color, size: 22)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Text(slice.name)
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    Text(Fmt.num(slice.total))
                        .font(.system(.caption, design: .rounded, weight: .semibold))
                        .monospacedDigit()
                        .privacySensitive()
                }
                Bar(share: Double(slice.total) / Double(Swift.max(max, 1)), tint: slice.color.color, height: 3)
            }
        }
    }
}

private struct Bar: View {
    let share: Double
    let tint: Color
    var height: CGFloat = 5

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.12))
                Capsule().fill(tint)
                    .frame(width: Swift.max(height, geo.size.width * Swift.min(share, 1)))
                    .widgetAccentable()
            }
        }
        .frame(height: height)
    }
}

/// The accent "+": opens the app on a new expense.
private struct AddButton: View {
    var body: some View {
        Button(intent: OpenNewExpenseIntent()) {
            Image(systemName: "plus")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.onBrand)
                .frame(width: 26, height: 26)
                .background(Color.brand, in: .circle)
                .widgetAccentable()
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Novi trošak")
    }
}

// MARK: - Lock Screen

private struct CircularView: View {
    let s: SpendSnapshot

    var body: some View {
        if let share = s.budgetShare {
            Gauge(value: Swift.min(share, 1)) {
                Image(systemName: "creditcard")
            } currentValueLabel: {
                Text("\(Int((share * 100).rounded()))%").privacySensitive()
            }
            .gaugeStyle(.accessoryCircularCapacity)
        } else {
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Text(Fmt.compact(s.total))
                        .font(.system(size: 15, weight: .bold))
                        .minimumScaleFactor(0.6)
                        .privacySensitive()
                    Text("din").font(.system(size: 10, weight: .medium))
                }
            }
        }
    }
}

private struct RectangularView: View {
    let s: SpendSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(s.title)
                .font(.caption.weight(.semibold))
                .widgetAccentable()
            Text(Fmt.din(s.total))
                .font(.headline)
                .monospacedDigit()
                .privacySensitive()
            if let share = s.budgetShare, let budget = s.budget {
                Gauge(value: Swift.min(share, 1)) {
                    Text("od \(Fmt.num(budget))")
                }
                .gaugeStyle(.accessoryLinearCapacity)
            } else if let days = s.daysToPayday {
                Text(days == 1 ? "plata sutra" : "plata za \(Fmt.days(days))").font(.caption)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct InlineView: View {
    let s: SpendSnapshot

    var body: some View {
        Text("\(Image(systemName: "creditcard")) \(Fmt.din(s.total))")
            .privacySensitive()
    }
}

/// No shared data to read: point to the app.
private struct UnavailableView: View {
    let family: WidgetFamily

    var body: some View {
        switch family {
        case .accessoryInline:
            Text("Spent")
        case .accessoryCircular, .accessoryRectangular:
            ZStack {
                AccessoryWidgetBackground()
                Text("Spent").font(.headline)
            }
        default:
            VStack(alignment: .leading, spacing: 4) {
                Text("Spent").font(.headline)
                Text("Otvori aplikaciju da se podaci pojave ovde.")
                    .font(.caption)
                    .foregroundStyle(.ink2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

#Preview(as: .systemSmall) {
    SpendWidget()
} timeline: {
    SpendEntry(date: .now, snapshot: .preview)
}

#Preview(as: .systemMedium) {
    SpendWidget()
} timeline: {
    SpendEntry(date: .now, snapshot: .preview)
}
