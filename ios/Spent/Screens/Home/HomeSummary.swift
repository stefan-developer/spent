import Foundation

/// Everything Pregled shows for one period, worked out from the raw data
/// (the calculations at the top of src/screens/Home.tsx).
struct HomeSummary {
    struct CategorySum: Identifiable {
        let category: Category
        let total: Int
        var id: ObjectIdentifier { ObjectIdentifier(category) }
    }

    struct CategoryBudget: Identifiable {
        let category: Category
        let limit: Int
        let spent: Int
        var id: ObjectIdentifier { ObjectIdentifier(category) }
        var over: Bool { spent > limit }
    }

    let range: DayRange
    let count: Int
    let total: Int
    /// Against the period before; nil when there's nothing to compare.
    let change: Comparison?
    /// Largest first, only categories with spending.
    let sums: [CategorySum]
    let budgets: [CategoryBudget]
    let recent: [Expense]
    /// 0 for a period still ahead: no average or comparison for entries made in advance.
    let elapsed: Int
    let average: Double
    let daysToPayday: Int?

    init(month: Month, cfg: PeriodCfg, categories: [Category], expenses: [Expense]) {
        let range = cfg.range(month)
        self.range = range
        let list = expenses.filter { range.contains($0.date) }
        count = list.count
        total = list.reduce(0) { $0 + $1.amount }
        change = Comparison(expenses, in: range, after: cfg.range(month.adding(-1)))

        var byCategory: [ObjectIdentifier: Int] = [:]
        for e in list {
            guard let c = e.category else { continue }
            byCategory[ObjectIdentifier(c), default: 0] += e.amount
        }
        sums = categories
            .compactMap { c in byCategory[ObjectIdentifier(c)].map { CategorySum(category: c, total: $0) } }
            .sorted { $0.total > $1.total }
        budgets = list.isEmpty ? [] : categories
            .filter { ($0.budget ?? 0) > 0 }
            .sorted { $0.order < $1.order }
            .map { CategoryBudget(category: $0, limit: $0.budget!, spent: byCategory[ObjectIdentifier($0)] ?? 0) }

        recent = Array(list.sorted(by: Expense.newestFirst).prefix(4))
        elapsed = range.elapsedDays
        average = count > 0 && elapsed > 0 ? Double(total) / Double(elapsed) : 0
        daysToPayday = cfg.salary ? range.daysLeft : nil
    }
}

/// Spending in one stretch of time against the one before it, by the same day (`DayRange.sameDays`).
struct Comparison {
    /// In dinars; below zero means less than before.
    let difference: Int
    /// The same in whole percents.
    let percent: Int

    /// Nil when there's nothing to compare: a stretch still ahead, or one of the two empty.
    init?(_ expenses: [Expense], in range: DayRange, after previous: DayRange) {
        let today = YMD.today()
        let before = range.sameDays(of: previous)
        // entries made ahead don't count until their day comes
        let now = expenses.filter { range.contains($0.date) && $0.date <= today }.reduce(0) { $0 + $1.amount }
        let then = expenses.filter { before.contains($0.date) }.reduce(0) { $0 + $1.amount }
        guard now > 0, then > 0 else { return nil }
        difference = now - then
        percent = Int((Double(now - then) / Double(then) * 100).rounded())
    }

    var less: Bool { difference < 0 }
}
