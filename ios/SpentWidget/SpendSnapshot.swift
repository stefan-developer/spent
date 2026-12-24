import SwiftData
import WidgetKit

/// What the widgets show, worked out once per refresh from the shared database: the same
/// numbers as the top of Pregled for the running period.
nonisolated struct SpendSnapshot: Sendable {
    struct Slice: Sendable, Identifiable {
        let id: Int
        let name: String
        let icon: String
        let color: ColorSlot
        let total: Int
    }

    /// "Decembar" / "Oktobarska plata"
    var title: String
    var total: Int
    var budget: Int?
    /// Against the previous period by the same day, when there's something to compare.
    var difference: Int?
    /// "u novembru" / "od prošle plate"
    var prevPhrase: String
    var daysToPayday: Int?
    /// The biggest categories, largest first.
    var top: [Slice]
    /// False when the app's data can't be reached (a build without the App Group).
    var available = true

    var budgetShare: Double? {
        guard let budget, budget > 0 else { return nil }
        return Double(total) / Double(budget)
    }

    static let preview = SpendSnapshot(
        title: "Decembar", total: 65_565, budget: 100_000, difference: -12_400,
        prevPhrase: "u novembru", daysToPayday: nil,
        top: [
            Slice(id: 0, name: "Stan", icon: "🏠", color: .violet, total: 42_000),
            Slice(id: 1, name: "Namirnice", icon: "🛒", color: .orange, total: 13_635),
            Slice(id: 2, name: "Auto", icon: "🚗", color: .blue, total: 8_700),
        ])

    static let unavailable = SpendSnapshot(
        title: "Spent", total: 0, budget: nil, difference: nil, prevPhrase: "",
        daysToPayday: nil, top: [], available: false)
}

extension SpendSnapshot {
    @MainActor
    static func load() -> SpendSnapshot {
        guard let container = SharedStore.widgetContainer() else { return .unavailable }
        let context = ModelContext(container)
        let cfg = Settings.load().periodCfg
        let month = cfg.current
        // only the running period and the one before it
        let from = cfg.range(month.adding(-1)).start, to = cfg.range(month).end
        let expenses = (try? context.fetch(FetchDescriptor<Expense>(
            predicate: #Predicate { $0.date >= from && $0.date <= to }))) ?? []
        let categories = (try? context.fetch(FetchDescriptor<Category>())) ?? []
        let summary = HomeSummary(month: month, cfg: cfg, categories: categories, expenses: expenses)

        return SpendSnapshot(
            title: cfg.title(month),
            total: summary.total,
            budget: Settings.load().monthlyBudget,
            difference: summary.change.flatMap { $0.difference == 0 ? nil : $0.difference },
            prevPhrase: cfg.prevPhrase(month),
            daysToPayday: summary.daysToPayday,
            top: summary.sums.prefix(3).enumerated().map { i, s in
                Slice(id: i, name: s.category.name, icon: s.category.icon,
                      color: s.category.color, total: s.total)
            })
    }
}

nonisolated struct SpendEntry: TimelineEntry {
    let date: Date
    let snapshot: SpendSnapshot
}

nonisolated struct SpendProvider: TimelineProvider {
    func placeholder(in context: Context) -> SpendEntry {
        SpendEntry(date: .now, snapshot: .preview)
    }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (SpendEntry) -> Void) {
        if context.isPreview {
            completion(SpendEntry(date: .now, snapshot: .preview))
            return
        }
        Task { @MainActor in
            completion(SpendEntry(date: .now, snapshot: SpendSnapshot.load()))
        }
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<SpendEntry>) -> Void) {
        Task { @MainActor in
            let entry = SpendEntry(date: .now, snapshot: SpendSnapshot.load())
            // the app asks for a refresh whenever data changes; days and periods turn at midnight
            let midnight = Calendar.current.startOfDay(for: .now.addingTimeInterval(86_400))
            completion(Timeline(entries: [entry], policy: .after(midnight)))
        }
    }
}
