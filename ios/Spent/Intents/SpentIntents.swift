import AppIntents
import SwiftData
import WidgetKit

// Siri, Shortcuts, Spotlight and the Action Button. These run in the app's process
// (in the background unless they open the app) and use the app's own database.

/// A category, as Siri and Shortcuts see it.
struct CategoryEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Kategorija"
    static let defaultQuery = CategoryQuery()

    /// The category's SwiftData identifier, encoded; survives renaming.
    let id: String
    let name: String
    let icon: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(icon) \(name)")
    }

    @MainActor
    init(_ category: Category) {
        id = Self.token(category.persistentModelID)
        name = category.name
        icon = CategoryIcon.symbol(for: category.icon) == nil ? category.icon : "🏷️"
    }

    /// Sorted keys so one category always gets the same string; still compare decoded
    /// identifiers (`persistentID(from:)`), never these strings, since their key order isn't promised.
    static func token(_ id: PersistentIdentifier) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return (try? encoder.encode(id))?.base64EncodedString() ?? ""
    }

    static func persistentID(from token: String) -> PersistentIdentifier? {
        guard let data = Data(base64Encoded: token) else { return nil }
        return try? JSONDecoder().decode(PersistentIdentifier.self, from: data)
    }

    /// The category this entity stands for, if it still exists.
    @MainActor
    func category(in context: ModelContext) -> Category? {
        guard let pid = Self.persistentID(from: id) else { return nil }
        return (try? context.fetch(FetchDescriptor<Category>(predicate: #Predicate { $0.persistentModelID == pid })))?.first
    }
}

struct CategoryQuery: EntityStringQuery {
    @MainActor
    private func categories() -> [Category] {
        let context = SharedStore.container.mainContext
        return (try? context.fetch(FetchDescriptor<Category>(sortBy: [SortDescriptor(\.order)]))) ?? []
    }

    @MainActor
    private func all() -> [CategoryEntity] { categories().map(CategoryEntity.init) }

    @MainActor
    func entities(for identifiers: [String]) async throws -> [CategoryEntity] {
        let wanted = Set(identifiers.compactMap(CategoryEntity.persistentID(from:)))
        return categories().filter { wanted.contains($0.persistentModelID) }.map(CategoryEntity.init)
    }

    @MainActor
    func suggestedEntities() async throws -> [CategoryEntity] { all() }

    /// "kafa" finds "Kafa i restorani"; letters with or without č, ć, š, ž, đ match.
    @MainActor
    func entities(matching string: String) async throws -> [CategoryEntity] {
        let needle = string.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        return all().filter {
            $0.name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).contains(needle)
        }
    }
}

enum SpentIntentError: Error, CustomLocalizedStringResourceConvertible {
    case categoryGone

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .categoryGone: "Ta kategorija više ne postoji."
        }
    }
}

/// "Dodaj trošak": amount and category, a note if you like; saved without opening the app.
struct AddExpenseIntent: AppIntent {
    static let title: LocalizedStringResource = "Dodaj trošak"
    static let description = IntentDescription("Upisuje trošak u Spent za danas, bez otvaranja aplikacije.")

    @Parameter(title: "Iznos", description: "U dinarima",
               requestValueDialog: "Koliko si potrošio?")
    var amount: Int

    @Parameter(title: "Kategorija", requestValueDialog: "U koju kategoriju?")
    var category: CategoryEntity

    @Parameter(title: "Beleška")
    var note: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Dodaj \(\.$amount) din u \(\.$category)") {
            \.$note
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard amount > 0 else {
            throw $amount.needsValueError("Iznos mora biti veći od nule. Koliko si potrošio?")
        }
        let context = SharedStore.container.mainContext
        guard let target = category.category(in: context) else { throw SpentIntentError.categoryGone }
        let cleanNote = note?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        context.insert(Expense(amount: amount, category: target, date: YMD.today(),
                               note: cleanNote.isEmpty ? nil : String(cleanNote.prefix(200))))
        try context.save()
        WidgetCenter.shared.reloadAllTimelines()
        return .result(dialog: "Upisano: \(Fmt.din(amount)), \(target.name).")
    }
}

/// "Koliko sam potrošio": what Pregled says for the running period, and what's left of the budget.
struct SpentThisPeriodIntent: AppIntent {
    static let title: LocalizedStringResource = "Koliko sam potrošio"
    static let description = IntentDescription("Kaže koliko je potrošeno u ovom mesecu ili od plate, i koliko je ostalo od budžeta.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<Int> {
        let context = SharedStore.container.mainContext
        Recurring.enterDue(context)
        let settings = Settings.load()
        let cfg = settings.periodCfg
        let range = cfg.range(cfg.current)
        let start = range.start, end = range.end
        let list = (try? context.fetch(FetchDescriptor<Expense>(
            predicate: #Predicate { $0.date >= start && $0.date <= end }))) ?? []
        let total = list.filter { !$0.outsideBudget }.reduce(0) { $0 + $1.amount }
        let all = list.reduce(0) { $0 + $1.amount }

        var text = "Potrošeno \(cfg.phrase(cfg.current)): \(Fmt.din(total))"
            + (all > total ? ", i još \(Fmt.din(all - total)) van budžeta. Ukupno \(Fmt.din(all))." : ".")
        if let budget = settings.monthlyBudget, budget > 0 {
            text += total > budget
                ? " Preko budžeta za \(Fmt.din(total - budget))."
                : " Od budžeta je ostalo \(Fmt.din(budget - total))."
        }
        return .result(value: total, dialog: "\(text)")
    }
}

/// Ready-made shortcuts: no setup, they show up in Shortcuts, Spotlight and Siri.
/// Siri doesn't speak Serbian, so the English phrases are there for a phone set to English.
struct SpentShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: AddExpenseIntent(), phrases: [
            "Dodaj trošak u \(.applicationName)",
            "Add an expense in \(.applicationName)",
            "Log an expense in \(.applicationName)",
        ], shortTitle: "Dodaj trošak", systemImageName: "plus.circle")
        AppShortcut(intent: SpentThisPeriodIntent(), phrases: [
            "Koliko sam potrošio u \(.applicationName)",
            "How much did I spend in \(.applicationName)",
        ], shortTitle: "Koliko sam potrošio", systemImageName: "chart.bar")
        AppShortcut(intent: OpenNewExpenseIntent(), phrases: [
            "Novi trošak u \(.applicationName)",
            "New expense in \(.applicationName)",
        ], shortTitle: "Novi trošak", systemImageName: "square.and.pencil")
    }

    static let shortcutTileColor: ShortcutTileColor = .lime // Shortcuts has no plain green; its lime is the nearest
}
