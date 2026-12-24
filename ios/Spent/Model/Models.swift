import Foundation
import SwiftData

/// The nine category colors (same slots as the web app's `ColorSlot`).
nonisolated enum ColorSlot: String, CaseIterable, Codable {
    case blue, orange, aqua, yellow, magenta, green, violet, red, gray
}

/// A spending category. Deleting one deletes its expenses, as on the web.
@Model
final class Category {
    var name: String
    /// An emoji, or one of the web app's glyph keys (e.g. "shopping-cart").
    var icon: String
    var colorRaw: String
    /// Optional monthly limit, in whole dinars.
    var budget: Int?
    var order: Int

    @Relationship(deleteRule: .cascade, inverse: \Expense.category)
    var expenses: [Expense] = []
    @Relationship(deleteRule: .cascade, inverse: \Recurring.category)
    var recurring: [Recurring] = []

    init(name: String, icon: String, color: ColorSlot, budget: Int? = nil, order: Int) {
        self.name = name
        self.icon = icon
        self.colorRaw = color.rawValue
        self.budget = budget
        self.order = order
    }

    var color: ColorSlot {
        get { ColorSlot(rawValue: colorRaw) ?? .gray }
        set { colorRaw = newValue.rawValue }
    }
}

/// One expense. `date` is a local calendar day, "YYYY-MM-DD", exactly as on the web,
/// so the period logic compares plain strings and never shifts with time zones.
@Model
final class Expense {
    /// Whole dinars.
    var amount: Int
    var date: String
    var tag: String?
    var note: String?
    var createdAt: Date
    var category: Category?
    /// A car loan, a new fridge: Pregled shows it beside the ring instead of in it, and it doesn't
    /// use up the budget or the category's limit. Istorija and Statistika count it.
    var outsideBudget: Bool = false
    /// Set when it repeats every month: on the one it began with and on every one entered since.
    var recurring: Recurring?

    init(amount: Int, category: Category, date: String, tag: String? = nil, note: String? = nil,
         outsideBudget: Bool = false, recurring: Recurring? = nil, createdAt: Date = .now) {
        self.amount = amount
        self.category = category
        self.date = date
        self.tag = tag
        self.note = note
        self.outsideBudget = outsideBudget
        self.recurring = recurring
        self.createdAt = createdAt
    }
}

extension Expense {
    /// Newest day first; within a day, newest entry first.
    static func newestFirst(_ a: Expense, _ b: Expense) -> Bool {
        a.date == b.date ? a.createdAt > b.createdAt : a.date > b.date
    }
}

/// An expense that repeats every month: what to enter, and when next.
@Model
final class Recurring {
    var amount: Int
    var tag: String?
    var note: String?
    var outsideBudget: Bool
    /// Day of the month; the last one in months that are shorter.
    var day: Int
    /// Comes with the salary instead, whatever date that is: a payday moved by a weekend would
    /// otherwise put two of them in one salary's period.
    var onPayday: Bool = false
    /// The day the next one is for, "YYYY-MM-DD".
    var next: String
    var category: Category?
    @Relationship(deleteRule: .nullify, inverse: \Expense.recurring)
    var expenses: [Expense] = []

    init(amount: Int, category: Category, day: Int, onPayday: Bool = false, next: String, tag: String? = nil,
         note: String? = nil, outsideBudget: Bool = false) {
        self.amount = amount
        self.category = category
        self.day = day
        self.onPayday = onPayday
        self.next = next
        self.tag = tag
        self.note = note
        self.outsideBudget = outsideBudget
    }

    /// The next one after a day. Without a payday set (any more), by the day of the month.
    static func next(after ymd: String, day: Int, onPayday: Bool, salary: Salary?) -> String {
        guard onPayday, let cfg = salary?.cfg else { return YMD.monthly(day, after: ymd) }
        return cfg.range(cfg.period(of: ymd).adding(1)).start
    }

    /// Enters everything that came due since the app was last open, each under its own date.
    /// Returns what it entered.
    @discardableResult
    static func enterDue(_ context: ModelContext) -> [Expense] {
        let today = YMD.today()
        let due = (try? context.fetch(FetchDescriptor<Recurring>(predicate: #Predicate { $0.next <= today }))) ?? []
        guard !due.isEmpty else { return [] }
        let salary = Settings.load().salary
        var entered: [Expense] = []
        for r in due {
            guard let category = r.category else { continue }
            while r.next <= today {
                let e = Expense(amount: r.amount, category: category, date: r.next, tag: r.tag, note: r.note,
                                outsideBudget: r.outsideBudget, recurring: r)
                context.insert(e)
                entered.append(e)
                r.next = next(after: r.next, day: r.day, onPayday: r.onPayday, salary: salary)
            }
        }
        if !entered.isEmpty { try? context.save() }
        return entered
    }
}
