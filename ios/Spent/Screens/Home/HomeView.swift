import SwiftData
import SwiftUI

/// Pregled: the period's total in the budget ring, spending by category, limits and recent expenses.
struct HomeView: View {
    @Binding var month: Month
    var showToast: (String) -> Void
    var onEdit: (Expense) -> Void
    var onSeeAll: () -> Void

    @Environment(SettingsStore.self) private var settings
    @Query(sort: \Category.order) private var categories: [Category]
    @Query private var expenses: [Expense]
    @State private var editsBudget = false

    var body: some View {
        let cfg = settings.periodCfg
        let summary = HomeSummary(month: month, cfg: cfg, categories: categories, expenses: expenses)
        let budget = settings.value.monthlyBudget.flatMap { $0 > 0 ? $0 : nil }
        let over = budget.map { summary.total > $0 } ?? false

        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    Hero(month: month, cfg: cfg, summary: summary, budget: budget,
                         onSetBudget: { editsBudget = true })
                        .padding(.top, 4)
                        .padding(.bottom, 14)
                    if summary.count == 0 {
                        EmptyCard(systemImage: "leaf.fill",
                                  title: "Nema troškova u ovom \(cfg.salary ? "periodu" : "mesecu")",
                                  detail: summary.elapsed == 0
                                      ? "Dodaj unapred pomoću + dugmeta" : "Dodaj prvi pomoću + dugmeta")
                    }
                    if !summary.sums.isEmpty || !summary.outsideSums.isEmpty {
                        ByCategoryCard(summary: summary, at: cfg.defaultDate(for: month))
                    }
                    if !summary.budgets.isEmpty {
                        LimitsCard(budgets: summary.budgets, at: cfg.defaultDate(for: month))
                    }
                    if !summary.recent.isEmpty {
                        RecentCard(expenses: summary.recent, onEdit: onEdit, onSeeAll: onSeeAll)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, .tabBottom)
                .animation(.snappy, value: month)
            }
            .background { Backdrop(color: over ? .danger : .brand).animation(.smooth, value: over) }
            .navigationTitle(cfg.title(month))
            .navigationSubtitle(Self.subtitle(cfg, summary.range))
            .toolbar {
                if settings.value.salary != nil {
                    // The segmented control is glass already; without this the toolbar adds its own capsule behind it.
                    ToolbarItem(placement: .topBarLeading) { PeriodToggle() }
                        .sharedBackgroundVisibility(.hidden)
                }
                StepperToolbar(prevLabel: cfg.prevLabel, nextLabel: cfg.nextLabel,
                               canNext: month < cfg.furthest(lastDate: expenses.map(\.date).max()),
                               onPrev: { month = month.adding(-1) },
                               onNext: { month = month.adding(1) })
            }
            .navigationDestination(for: CategoryRoute.self) { route in
                CategoryView(category: route.category, at: route.at, onEdit: onEdit)
            }
            .sensoryFeedback(.selection, trigger: month)
        }
        .sheet(isPresented: $editsBudget) {
            BudgetEditor(budget: settings.value.monthlyBudget, onDone: showToast)
        }
    }

    /// "još 8 dana", or from payday to payday "10. dec – 9. jan · plata za 17 dana". Just the days
    /// for a period that isn't under way.
    private static func subtitle(_ cfg: PeriodCfg, _ range: DayRange) -> String {
        guard let n = range.daysLeft else { return range.label }
        if cfg.salary { return "\(range.label) · plata \(n == 1 ? "stiže sutra" : "za \(Fmt.days(n))")" }
        return n == 1 ? "poslednji dan" : "još \(Fmt.days(n))"
    }
}

// MARK: - The top

/// The period at a glance: the total inside the budget ring, and what follows from it below.
/// Without a budget there's no ring, only the total. What's outside the budget is a line
/// on the side, with everything together after it.
private struct Hero: View {
    let month: Month
    let cfg: PeriodCfg
    let summary: HomeSummary
    let budget: Int?
    var onSetBudget: () -> Void

    var body: some View {
        VStack(spacing: 22) {
            if let budget {
                VStack(spacing: 14) {
                    SpendRing(fraction: Double(summary.total) / Double(budget),
                              color: Meter.color(summary.total, of: budget)) {
                        VStack(spacing: 2) {
                            Text("Potrošeno").font(.footnote.weight(.medium)).foregroundStyle(.ink2)
                            amount(size: 42)
                            Text("od \(Fmt.din(budget))").font(.footnote).foregroundStyle(.ink2)
                        }
                    }
                    .frame(width: 226, height: 226)
                    .accessibilityElement(children: .combine)
                    outsideLine
                }
            } else {
                VStack(spacing: 14) {
                    VStack(spacing: 0) {
                        Text("Potrošeno").font(.footnote.weight(.medium)).foregroundStyle(.ink2)
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            amount(size: 56)
                            Text("din").font(.title2.weight(.semibold)).foregroundStyle(.ink2)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    outsideLine
                    Button("Postavi budžet", action: onSetBudget)
                        .font(.footnote.weight(.semibold))
                        .buttonStyle(.glass)
                }
                .padding(.top, 14)
            }
            if !stats.isEmpty {
                HStack(spacing: 0) {
                    ForEach(stats) { stat in
                        if stat.id != stats.first?.id {
                            Rectangle().fill(.white.opacity(0.12)).frame(width: 1, height: 30)
                        }
                        StatView(stat: stat)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge) // the ring doesn't grow with the text inside it
    }

    @ViewBuilder private var outsideLine: some View {
        if summary.outside > 0 {
            let all = Text("ukupno \(Fmt.num(summary.total + summary.outside))").fontWeight(.semibold).foregroundStyle(.white)
            Text("+ \(Fmt.num(summary.outside)) van budžeta · \(all)")
                .font(.footnote)
                .foregroundStyle(.ink2)
                .contentTransition(.numericText(value: Double(summary.total + summary.outside)))
        }
    }

    private func amount(size: CGFloat) -> some View {
        Text(Fmt.num(summary.total))
            .font(.system(size: size, weight: .bold, design: .rounded))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .contentTransition(.numericText(value: Double(summary.total)))
    }

    /// What's left, how much that is per day, and the change since the last period; each only
    /// when it means something.
    private var stats: [Stat] {
        let daysLeft = summary.range.daysLeft
        guard summary.count > 0 || daysLeft != nil else { return [] }
        var stats: [Stat] = []
        let left = budget.map { $0 - summary.total }
        if let left {
            stats.append(left < 0
                ? Stat(value: Fmt.num(-left), label: "Preko budžeta", color: .danger)
                : Stat(value: Fmt.num(left), label: "Ostalo"))
        }
        if let left, left > 0, let daysLeft {
            stats.append(Stat(value: Fmt.num(left / daysLeft), label: "Možeš dnevno"))
        } else if summary.average > 0 {
            stats.append(Stat(value: Fmt.num(summary.average), label: "Dnevni prosek"))
        }
        if let change = summary.change {
            let percent = "\(Fmt.num(abs(change.percent)))%"
            let before = cfg.spanPrevPhrase(.month, summary.range)
            stats.append(Stat(
                value: change.percent == 0 ? "isto" : "\(change.less ? "↓" : "↑") \(percent)",
                label: cfg.salary ? "Prema prošloj" : "Prema \(Fmt.monthsLoc[month.adding(-1).month])",
                color: change.percent == 0 ? .white : change.less ? .good : .warn,
                spoken: change.percent == 0 ? "Isto kao \(before)"
                    : "\(percent) \(change.less ? "manje" : "više") nego \(before)"))
        }
        return stats
    }
}

private struct Stat: Identifiable {
    let value: String
    let label: String
    var color: Color = .white
    /// For VoiceOver, where an arrow doesn't say much.
    var spoken: String?
    var id: String { label }
}

private struct StatView: View {
    let stat: Stat

    var body: some View {
        VStack(spacing: 3) {
            Text(stat.value)
                .font(.system(size: 19, weight: .semibold, design: .rounded))
                .foregroundStyle(stat.color)
                .contentTransition(.numericText())
            Text(stat.label).font(.caption).foregroundStyle(.ink2)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(stat.spoken ?? "\(stat.label): \(stat.value) din")
    }
}

// MARK: - Cards

/// One bar for the whole period, then a row per category: the biggest ones, the rest on tap.
/// What's outside the budget follows under a line, without a share in the bar.
private struct ByCategoryCard: View {
    let summary: HomeSummary
    /// The day a category's page opens on: in the period on screen.
    let at: String
    @State private var showsAll = false

    /// How many get a color in the bar and a row right away. Nothing folds for a single one more.
    private var lead: Int { summary.sums.count <= 6 ? summary.sums.count : 5 }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Po kategorijama").font(.headline)
            if !summary.sums.isEmpty {
                SplitBar(parts: parts, total: summary.total)
                VStack(spacing: 0) {
                    ForEach(showsAll ? summary.sums : Array(summary.sums.prefix(lead))) { link($0) }
                    if summary.sums.count > lead { moreButton }
                }
            }
            if !summary.outsideSums.isEmpty {
                if !summary.sums.isEmpty { Divider().overlay(.white.opacity(0.07)) }
                VStack(spacing: 0) { ForEach(summary.outsideSums) { link($0, outside: true) } }
            }
        }
        .card(padding: 18)
    }

    private func link(_ s: HomeSummary.CategorySum, outside: Bool = false) -> some View {
        NavigationLink(value: CategoryRoute(category: s.category, at: at)) { row(s, outside: outside) }
            .buttonStyle(.plain)
    }

    private var moreButton: some View {
        Button {
            withAnimation(.snappy) { showsAll.toggle() }
        } label: {
            HStack(spacing: 4) {
                Text(showsAll ? "Prikaži manje" : "Još \(summary.sums.count - lead)")
                Image(systemName: showsAll ? "chevron.up" : "chevron.down").font(.caption2.weight(.bold))
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.brand)
            .frame(maxWidth: .infinity)
            .padding(.top, 14)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private var parts: [(color: Color, total: Int)] {
        let rest = summary.sums.dropFirst(lead).reduce(0) { $0 + $1.total }
        return summary.sums.prefix(lead).map { ($0.category.color.color, $0.total) }
            + (rest > 0 ? [(.white.opacity(0.28), rest)] : [])
    }

    private func row(_ s: HomeSummary.CategorySum, outside: Bool) -> some View {
        let percent = Double(s.total) / Double(max(summary.total, 1)) * 100
        return HStack(spacing: 12) {
            CategoryTile(icon: s.category.icon, color: s.category.color)
            Text(s.category.name)
                .font(.system(size: 16, weight: .medium))
                .lineLimit(1)
            Spacer(minLength: 8)
            Text(outside ? "van budžeta" : percent < 1 ? "<1%" : "\(Int(percent.rounded()))%")
                .font(.footnote)
                .monospacedDigit()
                .foregroundStyle(.ink3)
            Text(Fmt.num(s.total))
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .frame(minWidth: 62, alignment: .trailing)
        }
        .padding(.vertical, 6)
        .contentShape(.rect)
    }
}

/// The whole as one bar, split by share. The rows under it carry the names and amounts.
private struct SplitBar: View {
    let parts: [(color: Color, total: Int)]
    let total: Int

    var body: some View {
        GeometryReader { geo in
            let room = geo.size.width - CGFloat(max(parts.count - 1, 0)) * 2
            HStack(spacing: 2) {
                ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                    Rectangle()
                        .fill(part.color)
                        .frame(width: max(2, room * Double(part.total) / Double(max(total, 1))))
                }
            }
            .frame(width: geo.size.width, alignment: .leading)
            .clipShape(.capsule)
        }
        .frame(height: 12)
        .accessibilityHidden(true)
    }
}

/// Category limits as small rings around the icon.
private struct LimitsCard: View {
    let budgets: [HomeSummary.CategoryBudget]
    let at: String

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Limiti").font(.headline)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: min(budgets.count, 2)),
                      spacing: 14) {
                ForEach(budgets) { b in
                    NavigationLink(value: CategoryRoute(category: b.category, at: at)) { cell(b) }
                        .buttonStyle(.plain)
                }
            }
        }
        .card(padding: 18)
    }

    private func cell(_ b: HomeSummary.CategoryBudget) -> some View {
        let hue = b.category.color.color
        return HStack(spacing: 10) {
            SpendRing(fraction: Double(b.spent) / Double(b.limit),
                      color: Meter.color(b.spent, of: b.limit, hue: hue), width: 5) {
                // on a disc of its color, like the tiles: a dark emoji would get lost on the card
                CategoryIcon(icon: b.category.icon, color: hue, size: 17)
                    .fixedSize()
                    .frame(width: 32, height: 32)
                    .background(hue.opacity(0.3), in: .circle)
            }
            .frame(width: 50, height: 50)
            VStack(alignment: .leading, spacing: 1) {
                Text(b.category.name).font(.footnote.weight(.medium))
                Text(b.over ? "preko \(Fmt.num(b.spent - b.limit))" : "ostalo \(Fmt.num(b.limit - b.spent))")
                    .font(.footnote)
                    .foregroundStyle(b.over ? .danger : .ink2)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(.rect)
    }
}

private struct RecentCard: View {
    let expenses: [Expense]
    var onEdit: (Expense) -> Void
    var onSeeAll: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Nedavno").font(.headline)
                Spacer()
                Button("Sve", action: onSeeAll)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.brand)
            }
            ForEach(expenses) { e in
                Button { onEdit(e) } label: { ExpenseRow(expense: e, showDay: true) }
                    .buttonStyle(.plain)
            }
        }
        .card(padding: 18)
    }
}
