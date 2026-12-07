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
    let prevTotal: Int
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
        let prevRange = cfg.range(month.adding(-1))
        self.range = range
        let list = expenses.filter { range.contains($0.date) }
        count = list.count
        total = list.reduce(0) { $0 + $1.amount }
        prevTotal = expenses.filter { prevRange.contains($0.date) }.reduce(0) { $0 + $1.amount }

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

    var difference: Int { total - prevTotal }
    var showsDifference: Bool { elapsed > 0 && prevTotal > 0 && count > 0 && difference != 0 }
    var maxCategory: Int { sums.first?.total ?? 0 }
}
