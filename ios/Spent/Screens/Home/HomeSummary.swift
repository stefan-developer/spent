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
    /// Every entry of the period, the ones outside the budget too.
    let count: Int
    /// Everyday spending, what the budget is for: without what's outside it (`Expense.outsideBudget`).
    /// The change, the average, the limits and `sums` leave that out as well.
    let total: Int
    let outside: Int
    /// Against the period before; nil when there's nothing to compare.
    let change: Comparison?
    /// Largest first, only categories with spending.
    let sums: [CategorySum]
    let outsideSums: [CategorySum]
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
        let everyday = list.filter { !$0.outsideBudget }
        total = everyday.reduce(0) { $0 + $1.amount }
        outside = list.reduce(0) { $0 + $1.amount } - total
        change = Comparison(expenses.filter { !$0.outsideBudget }, in: range, after: cfg.range(month.adding(-1)))

        let byCategory = Self.byCategory(everyday)
        let outsideByCategory = Self.byCategory(list.filter(\.outsideBudget))
        func largestFirst(_ totals: [ObjectIdentifier: Int]) -> [CategorySum] {
            categories
                .compactMap { c in totals[ObjectIdentifier(c)].map { CategorySum(category: c, total: $0) } }
                .sorted { $0.total > $1.total }
        }
        sums = largestFirst(byCategory)
        outsideSums = largestFirst(outsideByCategory)
        budgets = list.isEmpty ? [] : categories
            .filter { ($0.budget ?? 0) > 0 }
            .sorted { $0.order < $1.order }
            .map { CategoryBudget(category: $0, limit: $0.budget!, spent: byCategory[ObjectIdentifier($0)] ?? 0) }

        recent = Array(list.sorted(by: Expense.newestFirst).prefix(4))
        elapsed = range.elapsedDays
        average = count > 0 && elapsed > 0 ? Double(total) / Double(elapsed) : 0
        daysToPayday = cfg.salary ? range.daysLeft : nil
    }

    private static func byCategory(_ expenses: [Expense]) -> [ObjectIdentifier: Int] {
        var totals: [ObjectIdentifier: Int] = [:]
        for e in expenses {
            guard let c = e.category else { continue }
            totals[ObjectIdentifier(c), default: 0] += e.amount
        }
        return totals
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
