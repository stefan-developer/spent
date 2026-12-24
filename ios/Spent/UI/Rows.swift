import SwiftUI

/// A thin horizontal bar: `fraction` of the width filled.
struct Bar: View {
    let fraction: Double
    let fill: Color
    let track: Color

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                Capsule().fill(fill)
                    .frame(width: geo.size.width * min(max(fraction, 0), 1))
            }
        }
        .frame(height: 8)
        .animation(.smooth(duration: 0.5), value: fraction)
    }
}

/// Progress toward a limit: the fill carries severity (hue → warning → over), the track is
/// a lighter step of the same hue. The parent shows the textual state.
struct Meter: View {
    let value: Int
    let max: Int
    var hue: Color = .brand

    var body: some View {
        Bar(fraction: max > 0 ? Double(value) / Double(max) : 0,
            fill: Self.color(value, of: max, hue: hue), track: hue.opacity(0.15))
    }

    /// The hue, a warning close to the limit, red over it. Rings use it too.
    static func color(_ value: Int, of max: Int, hue: Color = .brand) -> Color {
        if value > max { return .danger }
        return max > 0 && Double(value) / Double(max) >= 0.85 ? .warn : hue
    }
}

/// Category breakdown row: icon, name, amount and a bar sized against the largest category.
struct CategoryBarRow: View {
    let category: Category
    let total: Int
    let max: Int
    /// The row opens the category's page.
    var showsChevron = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                CategoryTile(icon: category.icon, color: category.color)
                Text(category.name)
                    .font(.system(size: 15, weight: .medium))
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(Fmt.din(total))
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                if showsChevron {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.ink3)
                }
            }
            Bar(fraction: max > 0 ? Swift.max(0.02, Double(total) / Double(max)) : 0,
                fill: category.color.color, track: .white.opacity(0.06))
                .padding(.leading, 46)
                .padding(.trailing, showsChevron ? 18 : 0)
        }
        .contentShape(.rect)
    }
}

/// One expense: category tile, title, tag and note or day, amount.
struct ExpenseRow: View {
    let expense: Expense
    var showDay = false
    /// The list is already one category: lead with the note instead.
    var noteAsTitle = false

    var body: some View {
        let category = expense.category
        let title = (noteAsTitle ? expense.note : nil) ?? category?.name ?? "Nepoznato"
        let subtitle = (noteAsTitle ? nil : expense.note) ?? (showDay ? Fmt.dayLabel(expense.date) : nil)
        HStack(spacing: 12) {
            CategoryTile(icon: category?.icon ?? "📦", color: category?.color ?? .gray, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .medium))
                    .lineLimit(1)
                if subtitle != nil || expense.tag != nil || expense.outsideBudget || expense.recurring != nil {
                    HStack(spacing: 6) {
                        // the same signs as on the entry screen's buttons
                        if expense.recurring != nil { mark("repeat", "Svakog meseca") }
                        if expense.outsideBudget { mark("circle.dashed", "Van budžeta") }
                        if let tag = expense.tag {
                            Text("#\(tag)")
                                .font(.system(size: 11, weight: .medium))
                                .lineLimit(1)
                                .foregroundStyle(.ink2)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(.white.opacity(0.08), in: .rect(cornerRadius: 6))
                        }
                        if let subtitle {
                            Text(subtitle).lineLimit(1)
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.ink3)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(Fmt.din(expense.amount))
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .layoutPriority(1)
        }
        .padding(.vertical, 10)
        .contentShape(.rect)
    }

    private func mark(_ systemImage: String, _ label: String) -> some View {
        Image(systemName: systemImage)
            .font(.system(size: 10, weight: .semibold))
            .accessibilityLabel(label)
    }
}
