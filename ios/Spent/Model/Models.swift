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

    init(amount: Int, category: Category, date: String, tag: String? = nil, note: String? = nil,
         createdAt: Date = .now) {
        self.amount = amount
        self.category = category
        self.date = date
        self.tag = tag
        self.note = note
        self.createdAt = createdAt
    }
}

extension Expense {
    /// Newest day first; within a day, newest entry first.
    static func newestFirst(_ a: Expense, _ b: Expense) -> Bool {
        a.date == b.date ? a.createdAt > b.createdAt : a.date > b.date
    }
}
