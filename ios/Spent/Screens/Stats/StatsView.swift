import SwiftData
import SwiftUI

/// Statistika (src/screens/Stats.tsx): the last six periods, four tiles, top categories and
/// tags. Tapping a category opens its page; tapping a tag shows its trend.
struct StatsView: View {
    var onEdit: (Expense) -> Void

    @Environment(SettingsStore.self) private var settings
    @Query(sort: \Category.order) private var categories: [Category]
    @Query private var expenses: [Expense]

    @State private var selectedTag: String?

    var body: some View {
        let cfg = settings.periodCfg
        let s = StatsSummary(cfg: cfg, categories: categories, expenses: expenses)

        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    if s.isEmpty {
                        EmptyCard(systemImage: "chart.bar.fill",
                                  title: "Statistika stiže sa prvim troškovima",
                                  detail: "Dodaj unos pomoću + dugmeta")
                    } else {
                        VStack(alignment: .leading, spacing: 16) {
                            Text(cfg.salary ? "Potrošnja po platama" : "Mesečna potrošnja").font(.headline)
                            TrendChart(data: s.points { _ in true })
                        }
                        .card()

                        tiles(s, cfg: cfg)

                        if !s.topCategories.isEmpty {
                            topCategories(s, cfg: cfg)
                        }
                        if !s.topTags.isEmpty {
                            tags(s)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, .tabBottom)
            }
            .background { Backdrop() }
            .navigationTitle("Statistika")
            .navigationSubtitle(cfg.salary ? "Poslednjih 6 plata" : "Poslednjih 6 meseci")
            .navigationDestination(for: CategoryRoute.self) { route in
                CategoryView(category: route.category, at: route.at, onEdit: onEdit)
            }
        }
    }

    private func tiles(_ s: StatsSummary, cfg: PeriodCfg) -> some View {
        Grid(horizontalSpacing: 12, verticalSpacing: 12) {
            GridRow {
                Tile(label: "Prosek mesečno", value: Fmt.din(s.average), sub: s.averageLabel)
                Tile(label: "Dnevni prosek", value: Fmt.din(s.dailyAverage),
                     sub: s.hasOutsideNow ? "i sa onim van budžeta" : cfg.phrase(s.now))
            }
            GridRow {
                Tile(label: "Najskuplji dan", value: s.maxDay.map { Fmt.din($0.total) } ?? "—",
                     sub: s.maxDay.map { Fmt.dayLabel($0.date) } ?? (cfg.salary ? "ovog perioda" : "ovog meseca"))
                Tile(label: "Ukupno", value: Fmt.din(s.yearTotal), sub: "u \(s.year).")
            }
        }
    }

    private func topCategories(_ s: StatsSummary, cfg: PeriodCfg) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Top kategorije (\(s.spanLabel))").font(.headline)
            ForEach(s.topCategories, id: \.category.persistentModelID) { item in
                // a category opens at its latest period with spending, not on an empty current one
                NavigationLink(value: CategoryRoute(category: item.category,
                                                    at: cfg.defaultDate(for: s.latestPeriod(of: item.category)))) {
                    CategoryBarRow(category: item.category, total: item.total,
                                   max: s.topCategories[0].total, showsChevron: true)
                }
                .buttonStyle(.plain)
            }
        }
        .card()
    }

    private func tags(_ s: StatsSummary) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Oznake (\(s.spanLabel))").font(.headline)
                Spacer()
                Text("tapni za trend").font(.caption).foregroundStyle(.ink3)
            }
            ForEach(s.topTags, id: \.key) { t in
                let active = selectedTag == t.key
                Button {
                    withAnimation(.snappy) { selectedTag = active ? nil : t.key }
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("#\(t.display)")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(active ? .brand : .white)
                                .lineLimit(1)
                            Spacer(minLength: 8)
                            Text(Fmt.din(t.total))
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                        }
                        Bar(fraction: max(0.02, Double(t.total) / Double(s.topTags[0].total)),
                            fill: active ? .brand : .brand.opacity(0.45), track: .white.opacity(0.06))
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
            if let key = selectedTag, let tag = s.topTags.first(where: { $0.key == key }) {
                Divider().overlay(.white.opacity(0.07))
                Text("#\(tag.display) po mesecima")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.ink2)
                TrendChart(data: s.points { $0.tag?.lowercased() == key })
                    .id(key)
            }
        }
        .card()
        .sensoryFeedback(.selection, trigger: selectedTag)
    }
}

private struct Tile: View {
    let label: String
    let value: String
    var sub: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(.ink3)
            Text(value)
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .minimumScaleFactor(0.7)
                .lineLimit(1)
                .padding(.top, 2)
            if let sub {
                Text(sub)
                    .font(.system(size: 11))
                    .foregroundStyle(.ink3)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 16)
    }
}

/// The numbers behind Statistika: the last six periods (oldest first) up to the end of the
/// current one, so entries made further ahead stay out, plus this calendar year.
struct StatsSummary {
    struct CategoryTotal {
        let category: Category
        let total: Int
    }

    struct TagTotal {
        let key: String
        let display: String
        let total: Int
    }

    let cfg: PeriodCfg
    let now: Month
    let periods: [(month: Month, range: DayRange)]
    let six: [Expense]
    let year: Int
    let yearTotal: Int
    /// A period's spending, over the `wholePeriods` among the six (see `DayRange.isWhole`; ones
    /// without entries don't count). Until there is a whole one, the running period so far.
    let average: Double
    let wholePeriods: Int
    let dailyAverage: Double
    /// Pregled's average is without what's outside the budget; here everything counts, and the tile
    /// says so.
    let hasOutsideNow: Bool
    let maxDay: (date: String, total: Int)?
    let topCategories: [CategoryTotal]
    let topTags: [TagTotal]

    init(cfg: PeriodCfg, categories: [Category], expenses: [Expense]) {
        self.cfg = cfg
        let now = cfg.current
        self.now = now
        let periods = (0..<6).map { i in
            let m = now.adding(i - 5)
            return (month: m, range: cfg.range(m))
        }
        self.periods = periods
        let cur = periods[5].range
        let six = expenses.filter { $0.date >= periods[0].range.start && $0.date <= cur.end }
        self.six = six

        let year = YMD.parts(YMD.today()).year
        self.year = year
        yearTotal = expenses.filter { $0.date.hasPrefix("\(year)-") }.reduce(0) { $0 + $1.amount }

        let firstEntry = expenses.map(\.date).min() ?? ""
        let totals = periods.map { p in six.filter { p.range.contains($0.date) }.reduce(0) { $0 + $1.amount } }
        let whole = zip(periods, totals)
            .filter { period, total in period.range.isWhole(since: firstEntry) && total > 0 }
            .map { $0.1 }
        wholePeriods = whole.count
        average = whole.isEmpty ? Double(totals[5]) : Double(whole.reduce(0, +)) / Double(whole.count)

        let current = six.filter { cur.contains($0.date) }
        hasOutsideNow = current.contains(where: \.outsideBudget)
        let currentTotal = current.reduce(0) { $0 + $1.amount }
        dailyAverage = current.isEmpty ? 0 : Double(currentTotal) / Double(max(1, cur.elapsedDays))

        var byDay: [String: Int] = [:]
        for e in current { byDay[e.date, default: 0] += e.amount }
        maxDay = byDay.sorted { $0.key < $1.key }
            .reduce(nil as (date: String, total: Int)?) { best, item in
                best == nil || item.value > best!.total ? (item.key, item.value) : best
            }

        var byCategory: [ObjectIdentifier: Int] = [:]
        for e in six {
            guard let c = e.category else { continue }
            byCategory[ObjectIdentifier(c), default: 0] += e.amount
        }
        topCategories = Array(categories
            .compactMap { c in byCategory[ObjectIdentifier(c)].map { CategoryTotal(category: c, total: $0) } }
            .sorted { $0.total > $1.total }
            .prefix(5))

        var tags: [String: TagTotal] = [:]
        var order: [String] = []
        for e in six.sorted(by: { $0.date < $1.date }) {
            guard let t = e.tag else { continue }
            let key = t.lowercased()
            if let s = tags[key] { tags[key] = TagTotal(key: key, display: s.display, total: s.total + e.amount) }
            else { tags[key] = TagTotal(key: key, display: t, total: e.amount); order.append(key) }
        }
        topTags = Array(order.enumerated()
            .sorted { a, b in
                let ta = tags[a.element]!.total, tb = tags[b.element]!.total
                return ta != tb ? ta > tb : a.offset < b.offset
            }
            .prefix(6)
            .map { tags[$0.element]! })
    }

    var isEmpty: Bool { six.isEmpty && yearTotal == 0 }
    var spanLabel: String { cfg.salary ? "6 plata" : "6 mes." }

    /// What `average` is made of: "poslednjih 5 celih plata".
    var averageLabel: String {
        switch wholePeriods {
        case 0: cfg.salary ? "za sada samo ova plata" : "za sada samo ovaj mesec"
        case 1: cfg.salary ? "poslednja cela plata" : "poslednji ceo mesec"
        case 2...4: cfg.salary ? "poslednje \(wholePeriods) cele plate" : "poslednja \(wholePeriods) cela meseca"
        default: "poslednjih \(wholePeriods) celih \(cfg.salary ? "plata" : "meseci")"
        }
    }

    /// Six columns, one per period, of the expenses `keep` lets through.
    func points(_ keep: (Expense) -> Bool) -> [TrendPoint] {
        var totals = Array(repeating: 0, count: 6)
        for e in six where keep(e) {
            if let i = periods.firstIndex(where: { $0.range.contains(e.date) }) { totals[i] += e.amount }
        }
        return periods.enumerated().map { i, p in
            TrendPoint(id: i, label: Fmt.monthsShort[p.month.month],
                       name: cfg.salary ? PeriodCfg.salaryName(p.month) : Fmt.monthsNom[p.month.month],
                       total: totals[i], current: i == 5)
        }
    }

    /// The latest period (up to today) in which the category has spending, else now.
    func latestPeriod(of category: Category) -> Month {
        let today = YMD.today()
        let last = six.filter { $0.category === category && $0.date <= today }.map(\.date).max()
        return last.map { cfg.period(of: $0) } ?? now
    }
}
