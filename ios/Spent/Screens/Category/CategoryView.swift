import SwiftData
import SwiftUI

/// A category's page (src/components/CategoryPage.tsx): its expenses by week, period (month
/// or salary) or year, with total, change, spread and limit. While it's on screen, "+" adds
/// straight into this category.
struct CategoryView: View {
    let category: Category
    var onEdit: (Expense) -> Void

    @Environment(SettingsStore.self) private var settings
    @Environment(AddTarget.self) private var addTarget
    @Environment(\.dismiss) private var dismiss
    @Query private var expenses: [Expense]

    @State private var span: Span = .month
    /// The day being looked at: today, or the near end of the stretch on screen.
    @State private var at: String
    @State private var owner = UUID()

    init(category: Category, at: String, onEdit: @escaping (Expense) -> Void) {
        self.category = category
        self.onEdit = onEdit
        _at = State(initialValue: at)
    }

    var body: some View {
        if category.modelContext == nil || category.isDeleted {
            // deleted in Još while this page was open in another tab
            Color.black.onAppear { dismiss() }
        } else {
            page
        }
    }

    @ViewBuilder private var page: some View {
        let cfg = settings.periodCfg
        let range = cfg.spanRange(span, at)
        let mineAll = expenses.filter { $0.category === category }
        let list = mineAll.filter { range.contains($0.date) }.sorted(by: Expense.newestFirst)
        let total = list.reduce(0) { $0 + $1.amount }
        let change = Comparison(mineAll, in: range, after: cfg.spanStep(span, range, -1))
        let allTotal = expenses.filter { range.contains($0.date) }.reduce(0) { $0 + $1.amount }

        // forward: always one past now (to enter ahead), further only where this category has entries
        let ahead = cfg.spanStep(span, cfg.spanRange(span, YMD.today()), 1).start
        let furthest = max(ahead, mineAll.map(\.date).max() ?? "")
        let canNext = cfg.spanStep(span, range, 1).start <= furthest

        ScrollView {
            VStack(spacing: 12) {
                Picker("Period", selection: spanBinding(cfg: cfg, range: range)) {
                    Text("Nedelja").tag(Span.week)
                    Text(cfg.salary ? "Plata" : "Mesec").tag(Span.month)
                    Text("Godina").tag(Span.year)
                }
                .pickerStyle(.segmented)
                .padding(.bottom, 4)

                totalCard(cfg: cfg, range: range, list: list, total: total, change: change,
                          allTotal: allTotal)

                if span == .month, let budget = category.budget, budget > 0 {
                    limitCard(total: list.filter { !$0.outsideBudget }.reduce(0) { $0 + $1.amount }, budget: budget)
                }

                if list.isEmpty {
                    EmptyCard(systemImage: "leaf.fill", title: "Nema troškova \(cfg.spanPhrase(span, range))",
                              detail: range.elapsedDays == 0 ? "Dodaj unapred pomoću + dugmeta" : "Dodaj pomoću + dugmeta")
                } else if span == .year {
                    ForEach(Self.byMonth(list), id: \.month) { group in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(Fmt.monthsNom[group.month]).font(.subheadline.weight(.semibold))
                                Spacer()
                                Text(Fmt.din(group.items.reduce(0) { $0 + $1.amount }))
                                    .font(.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(.ink3)
                            }
                            .padding(.horizontal, 4)
                            .padding(.top, 4)
                            ExpenseCard(expenses: group.items, showDay: true, noteAsTitle: true, onEdit: onEdit)
                        }
                    }
                } else {
                    ExpenseCard(title: "Troškovi", expenses: list, showDay: true, noteAsTitle: true, onEdit: onEdit)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, .tabBottom)
            .animation(.snappy, value: range)
        }
        .background { Backdrop(color: category.color.color) }
        .navigationTitle(category.name)
        .toolbar {
            StepperToolbar(prevLabel: labels.prev, nextLabel: labels.next, canNext: canNext,
                           onPrev: { at = cfg.spanStep(span, range, -1).clampedToday },
                           onNext: { at = cfg.spanStep(span, range, 1).clampedToday })
        }
        .sensoryFeedback(.selection, trigger: range)
        .onAppear { addTarget.claim(owner, category: category, date: range.clampedToday) }
        .onChange(of: range) { _, new in addTarget.claim(owner, category: category, date: new.clampedToday) }
        .onDisappear { addTarget.release(owner) }
    }

    private var labels: (prev: String, next: String) {
        switch span {
        case .week: ("Prethodna nedelja", "Sledeća nedelja")
        case .month: (settings.periodCfg.prevLabel, settings.periodCfg.nextLabel)
        case .year: ("Prethodna godina", "Sledeća godina")
        }
    }

    /// Switching span keeps looking at about the same time.
    private func spanBinding(cfg: PeriodCfg, range: DayRange) -> Binding<Span> {
        Binding(get: { span }, set: { to in
            guard to != span else { return }
            at = cfg.switchSpan(to: to, from: range, at: at)
            span = to
        })
    }

    // MARK: Cards

    private func totalCard(cfg: PeriodCfg, range: DayRange, list: [Expense], total: Int, change: Comparison?,
                           allTotal: Int) -> some View
    {
        let phrase = cfg.spanPhrase(span, range)
        // "ove nedelje" doesn't say which days; an older week's phrase already is its dates
        let caption = span == .week && phrase != range.label ? "\(phrase) · \(range.label)" : phrase
        let share = allTotal > 0 ? Double(total) / Double(allTotal) * 100 : 0
        let perMonth = span == .year ? monthlyAverage(list, year: YMD.parts(range.start).year) : 0

        return VStack(alignment: .leading, spacing: 0) {
            Text("Potrošeno \(caption)")
                .font(.footnote)
                .foregroundStyle(.ink2)
                .padding(.trailing, 48) // clear of the category tile
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(Fmt.num(total))
                    .font(.system(size: 46, weight: .bold, design: .rounded))
                    .contentTransition(.numericText(value: Double(total)))
                Text("din")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.ink2)
            }
            .padding(.top, 6)
            if let change, change.difference != 0 {
                let sentence = "\(Fmt.num(abs(change.difference))) din \(change.less ? "manje" : "više") nego \(cfg.spanPrevPhrase(span, range))"
                Text("\(change.less ? "↓" : "↑") \(sentence)")
                    .accessibilityLabel(sentence)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(change.less ? .good : .warn)
                    .padding(.top, 12)
            }
            if !list.isEmpty {
                Text("\(Self.entries(list.count)) · \(share < 1 ? "<1" : String(Int(share.rounded())))% ukupne potrošnje")
                    .font(.footnote)
                    .foregroundStyle(.ink2)
                    .padding(.top, 4)
            }
            if perMonth > 0 {
                Text("Prosečno \(Fmt.din(perMonth)) mesečno")
                    .font(.footnote)
                    .foregroundStyle(.ink2)
                    .padding(.top, 4)
            }
            if !list.isEmpty {
                TrendChart(data: columns(range: range, list: list), hue: category.color.color, flat: true)
                    .id("\(span)\(range.start)")
                    .padding(.top, 20)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .topTrailing) {
            CategoryTile(icon: category.icon, color: category.color)
        }
        .card()
    }

    private func limitCard(total: Int, budget: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Mesečni limit").font(.subheadline.weight(.medium))
                Spacer()
                Text("\(Fmt.num(total)) / \(Fmt.num(budget)) din")
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(.ink2)
            }
            Meter(value: total, max: budget, hue: category.color.color)
            if total > budget {
                Label("Preko limita za \(Fmt.num(total - budget)) din", systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.danger)
            }
        }
        .card(padding: 16)
    }

    // MARK: Data

    private static let weekdays = ["pon", "uto", "sre", "čet", "pet", "sub", "ned"]

    private static func entries(_ n: Int) -> String {
        "\(n) \(n % 10 == 1 && n % 100 != 11 ? "unos" : "unosa")"
    }

    /// The spending spread across the range: by day for a week or period, by month for a year.
    private func columns(range: DayRange, list: [Expense]) -> [TrendPoint] {
        let today = YMD.today()
        if span == .year {
            var totals = Array(repeating: 0, count: 12)
            for e in list { totals[YMD.parts(e.date).month - 1] += e.amount }
            let year = range.start.prefix(4)
            return totals.enumerated().map { m, total in
                TrendPoint(id: m, label: Fmt.monthsShort[m], name: Fmt.monthsNom[m], total: total,
                           current: today.prefix(7) == "\(year)-\(String(format: "%02d", m + 1))")
            }
        }
        var byDay: [String: Int] = [:]
        for e in list { byDay[e.date, default: 0] += e.amount }
        return (0..<range.days).map { i in
            let date = YMD.addDays(range.start, i)
            return TrendPoint(
                id: i,
                // a week names its days; a period marks every 7th date
                label: span == .week ? Self.weekdays[i] : i % 7 == 0 ? "\(YMD.parts(date).day)." : "",
                name: Fmt.dayLabel(date), total: byDay[date] ?? 0, current: date == today)
        }
    }

    /// What the category takes a month, over the year's whole months (see `DayRange.isWhole`),
    /// the ones without it included. 0 until there are two.
    private func monthlyAverage(_ list: [Expense], year: Int) -> Double {
        guard let firstEntry = expenses.map(\.date).min() else { return 0 }
        let months = (0..<12).map { PeriodCfg.calendar.range(Month(year: year, month: $0)) }
            .filter { $0.isWhole(since: firstEntry) }
        guard months.count >= 2 else { return 0 }
        let total = list.filter { e in months.contains { $0.contains(e.date) } }.reduce(0) { $0 + $1.amount }
        return Double(total) / Double(months.count)
    }

    /// A year's entries month by month (the list is newest first).
    private static func byMonth(_ list: [Expense]) -> [(month: Int, items: [Expense])] {
        var groups: [(month: Int, items: [Expense])] = []
        for e in list {
            let m = YMD.parts(e.date).month - 1
            if groups.last?.month == m { groups[groups.count - 1].items.append(e) }
            else { groups.append((m, [e])) }
        }
        return groups
    }
}

/// Where "+" adds while a category's page is on screen: into that category, on a day in the
/// stretch shown. Pages claim it when they appear and give it back when they go.
@Observable
final class AddTarget {
    private(set) var category: Category?
    private(set) var date = ""
    private var owner: UUID?

    func claim(_ owner: UUID, category: Category, date: String) {
        self.owner = owner
        self.category = category
        self.date = date
    }

    func release(_ owner: UUID) {
        guard self.owner == owner else { return }
        self.owner = nil
        category = nil
    }
}
