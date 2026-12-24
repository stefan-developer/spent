import Foundation
import SwiftData

/// The web app's JSON backup (src/lib/backup.ts). Files go both ways: a backup saved in the
/// web app imports here, and one exported here imports into the web app, which skips what it
/// doesn't know: `outsideBudget`, `recurring` and `recurringId`.
enum Backup {
    struct ImportError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    // MARK: Export

    nonisolated struct File: Encodable {
        var app = "spent"
        var version = 1
        var exportedAt: String
        var monthlyBudget: Int?
        var salary: Salary?
        var categories: [CategoryRecord]
        var expenses: [ExpenseRecord]
        var recurring: [RecurringRecord]
    }

    nonisolated struct CategoryRecord: Encodable {
        var id: Int
        var name: String
        var icon: String
        var color: String
        var budget: Int?
        var order: Int
    }

    nonisolated struct ExpenseRecord: Encodable {
        var id: Int
        var amount: Int
        var categoryId: Int
        var date: String
        var tag: String?
        var note: String?
        /// Milliseconds since 1970, like JavaScript's `Date.now()`.
        var createdAt: Int64
        /// Only written when true.
        var outsideBudget: Bool?
        var recurringId: Int?
    }

    nonisolated struct RecurringRecord: Encodable {
        var id: Int
        var amount: Int
        var categoryId: Int
        var day: Int
        var onPayday: Bool
        var next: String
        var tag: String?
        var note: String?
        var outsideBudget: Bool
    }

    static var exportFilename: String { "spent-backup-\(YMD.today()).json" }

    /// Everything as backup JSON. Ids are numbered fresh: the file only has to be consistent
    /// with itself.
    static func export(_ context: ModelContext, settings: Settings) throws -> Data {
        let categories = try context.fetch(FetchDescriptor<Category>(sortBy: [SortDescriptor(\.order)]))
        let expenses = try context.fetch(FetchDescriptor<Expense>()).sorted { a, b in
            a.date == b.date ? a.createdAt < b.createdAt : a.date < b.date
        }

        var ids: [PersistentIdentifier: Int] = [:]
        let catRecords = categories.enumerated().map { i, c in
            ids[c.persistentModelID] = i + 1
            return CategoryRecord(id: i + 1, name: c.name, icon: c.icon, color: c.colorRaw,
                                  budget: c.budget, order: c.order)
        }
        var recurringIds: [PersistentIdentifier: Int] = [:]
        var recRecords: [RecurringRecord] = []
        for r in try context.fetch(FetchDescriptor<Recurring>(sortBy: [SortDescriptor(\.next)])) {
            guard let c = r.category, let catId = ids[c.persistentModelID] else { continue }
            let id = recRecords.count + 1
            recurringIds[r.persistentModelID] = id
            recRecords.append(RecurringRecord(id: id, amount: r.amount, categoryId: catId, day: r.day,
                                              onPayday: r.onPayday, next: r.next,
                                              tag: r.tag, note: r.note, outsideBudget: r.outsideBudget))
        }
        var expRecords: [ExpenseRecord] = []
        for e in expenses {
            guard let c = e.category, let catId = ids[c.persistentModelID] else { continue }
            expRecords.append(ExpenseRecord(
                id: expRecords.count + 1, amount: e.amount, categoryId: catId, date: e.date,
                tag: e.tag, note: e.note,
                createdAt: Int64((e.createdAt.timeIntervalSince1970 * 1000).rounded()),
                outsideBudget: e.outsideBudget ? true : nil,
                recurringId: e.recurring.flatMap { recurringIds[$0.persistentModelID] }))
        }

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let file = File(exportedAt: iso.string(from: .now), monthlyBudget: settings.monthlyBudget,
                        salary: settings.salary, categories: catRecords, expenses: expRecords,
                        recurring: recRecords)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(file)
    }

    // MARK: CSV

    static var csvFilename: String { "spent-expenses-\(YMD.today()).csv" }

    /// Every expense as a row for Excel or Google Sheets (src/lib/backup.ts, `exportCSV`):
    /// semicolons between columns, and a BOM so Excel reads š, č, ž as UTF-8.
    static func csv(_ context: ModelContext) throws -> Data {
        let expenses = try context.fetch(FetchDescriptor<Expense>(
            sortBy: [SortDescriptor(\.date), SortDescriptor(\.createdAt)]))
        func escape(_ v: String) -> String {
            v.contains(where: { $0 == "\"" || $0 == ";" || $0 == "\n" })
                ? "\"" + v.replacingOccurrences(of: "\"", with: "\"\"") + "\""
                : v
        }
        var rows = ["Datum;Iznos;Kategorija;Oznaka;Beleška"]
        for e in expenses {
            rows.append([e.date, String(e.amount), escape(e.category?.name ?? ""), escape(e.tag ?? ""),
                         escape(e.note ?? "")].joined(separator: ";"))
        }
        return Data(("\u{FEFF}" + rows.joined(separator: "\n")).utf8)
    }

    // MARK: Import

    /// Replaces all categories and expenses with the backup's contents, and takes its budget
    /// and payday when it has them. Validation mirrors the web's `importJSON`: bad items are
    /// skipped, not fatal. Returns the imported counts.
    @discardableResult
    static func importData(_ data: Data, into context: ModelContext, settings: SettingsStore) throws
        -> (categories: Int, expenses: Int)
    {
        guard (try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])) != nil else {
            throw ImportError(message: "Fajl nije ispravan JSON.")
        }
        guard let raw = try? JSONDecoder().decode(RawFile.self, from: data), raw.app == "spent",
              let rawCats = raw.categories, let rawExps = raw.expenses
        else {
            throw ImportError(message: "Ovo ne liči na Spent backup fajl.")
        }

        struct Cat { let id: Double; let name, icon: String; let color: ColorSlot; let budget: Int?; let order: Int }
        let cats: [Cat] = rawCats.compactMap(\.value)
            .filter { $0.id != nil && $0.name != nil }
            .enumerated()
            .map { i, c in
                Cat(id: c.id!, name: c.name!, icon: c.icon ?? "📦",
                    color: c.color.flatMap(ColorSlot.init(rawValue:)) ?? .gray,
                    budget: c.budget.flatMap { $0 > 0 ? Int($0.rounded()) : nil },
                    order: c.order.map { Int($0) } ?? i)
            }
        guard !cats.isEmpty else { throw ImportError(message: "Backup ne sadrži nijednu kategoriju.") }
        let catIds = Set(cats.map(\.id))

        let exps = rawExps.compactMap(\.value).filter { e in
            e.id != nil && (e.amount ?? 0) > 0 && e.date.map(YMD.isValid) == true
                && e.categoryId.map(catIds.contains) == true
        }

        // replace everything
        for e in try context.fetch(FetchDescriptor<Expense>()) { context.delete(e) }
        for r in try context.fetch(FetchDescriptor<Recurring>()) { context.delete(r) }
        for c in try context.fetch(FetchDescriptor<Category>()) { context.delete(c) }

        var byId: [Double: Category] = [:]
        for c in cats where byId[c.id] == nil {
            let model = Category(name: c.name, icon: c.icon, color: c.color, budget: c.budget, order: c.order)
            context.insert(model)
            byId[c.id] = model
        }
        func clean(_ s: String?) -> String? {
            let t = s?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return t.isEmpty ? nil : t
        }
        var recurringById: [Double: Recurring] = [:]
        for r in (raw.recurring ?? []).compactMap(\.value) {
            guard let id = r.id, recurringById[id] == nil, let amount = r.amount, amount > 0,
                  let day = r.day, (1...31).contains(day), let next = r.next, YMD.from(YMD.date(next)) == next,
                  let category = r.categoryId.flatMap({ byId[$0] }) else { continue }
            let model = Recurring(amount: Int(amount.rounded()), category: category, day: Int(day),
                                  onPayday: r.onPayday ?? false, next: next,
                                  tag: clean(r.tag).map { String($0.prefix(24)) }, note: clean(r.note),
                                  outsideBudget: r.outsideBudget ?? false)
            context.insert(model)
            recurringById[id] = model
        }
        for e in exps {
            context.insert(Expense(
                amount: Int(e.amount!.rounded()),
                category: byId[e.categoryId!]!,
                date: e.date!,
                tag: clean(e.tag).map { String($0.prefix(24)) },
                note: clean(e.note),
                outsideBudget: e.outsideBudget ?? false,
                recurring: e.recurringId.flatMap { recurringById[$0] },
                createdAt: e.createdAt.map { Date(timeIntervalSince1970: $0 / 1000) } ?? .now))
        }
        try context.save()

        settings.update { s in
            if let budget = raw.monthlyBudget, budget > 0 { s.monthlyBudget = Int(budget.rounded()) }
            if let salary = Salary.parse(day: raw.salary?.day, forPrevMonth: raw.salary?.forPrevMonth,
                                         beforeWeekend: raw.salary?.beforeWeekend) {
                s.salary = salary
            }
        }
        Recurring.enterDue(context) // what came due since the backup was made
        return (byId.count, exps.count)
    }

    // Lenient mirrors of the file: a field of the wrong type reads as missing, and an item
    // that isn't an object at all reads as nil, the way the web checks `typeof`.

    nonisolated private struct RawFile: Decodable {
        let app: String?
        let monthlyBudget: Double?
        let salary: RawSalary?
        let categories: [Lossy<RawCategory>]?
        let expenses: [Lossy<RawExpense>]?
        let recurring: [Lossy<RawRecurring>]?

        enum CodingKeys: CodingKey { case app, monthlyBudget, salary, categories, expenses, recurring }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            app = try? c.decode(String.self, forKey: .app)
            monthlyBudget = try? c.decode(Double.self, forKey: .monthlyBudget)
            salary = try? c.decode(RawSalary.self, forKey: .salary)
            categories = try? c.decode([Lossy<RawCategory>].self, forKey: .categories)
            expenses = try? c.decode([Lossy<RawExpense>].self, forKey: .expenses)
            recurring = try? c.decode([Lossy<RawRecurring>].self, forKey: .recurring)
        }
    }

    nonisolated private struct RawSalary: Decodable {
        let day: Double?
        let forPrevMonth: Bool?
        let beforeWeekend: Bool?

        enum CodingKeys: CodingKey { case day, forPrevMonth, beforeWeekend }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            day = try? c.decode(Double.self, forKey: .day)
            forPrevMonth = try? c.decode(Bool.self, forKey: .forPrevMonth)
            beforeWeekend = try? c.decode(Bool.self, forKey: .beforeWeekend)
        }
    }

    nonisolated private struct RawCategory: Decodable {
        let id: Double?
        let name: String?
        let icon: String?
        let color: String?
        let budget: Double?
        let order: Double?

        enum CodingKeys: CodingKey { case id, name, icon, color, budget, order }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try? c.decode(Double.self, forKey: .id)
            name = try? c.decode(String.self, forKey: .name)
            icon = try? c.decode(String.self, forKey: .icon)
            color = try? c.decode(String.self, forKey: .color)
            budget = try? c.decode(Double.self, forKey: .budget)
            order = try? c.decode(Double.self, forKey: .order)
        }
    }

    nonisolated private struct RawExpense: Decodable {
        let id: Double?
        let amount: Double?
        let categoryId: Double?
        let date: String?
        let tag: String?
        let note: String?
        let createdAt: Double?
        let outsideBudget: Bool?
        let recurringId: Double?

        enum CodingKeys: CodingKey {
            case id, amount, categoryId, date, tag, note, createdAt, outsideBudget, recurringId
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try? c.decode(Double.self, forKey: .id)
            amount = try? c.decode(Double.self, forKey: .amount)
            categoryId = try? c.decode(Double.self, forKey: .categoryId)
            date = try? c.decode(String.self, forKey: .date)
            tag = try? c.decode(String.self, forKey: .tag)
            note = try? c.decode(String.self, forKey: .note)
            createdAt = try? c.decode(Double.self, forKey: .createdAt)
            outsideBudget = try? c.decode(Bool.self, forKey: .outsideBudget)
            recurringId = try? c.decode(Double.self, forKey: .recurringId)
        }
    }

    nonisolated private struct RawRecurring: Decodable {
        let id: Double?
        let amount: Double?
        let categoryId: Double?
        let day: Double?
        let onPayday: Bool?
        let next: String?
        let tag: String?
        let note: String?
        let outsideBudget: Bool?

        enum CodingKeys: CodingKey { case id, amount, categoryId, day, onPayday, next, tag, note, outsideBudget }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try? c.decode(Double.self, forKey: .id)
            amount = try? c.decode(Double.self, forKey: .amount)
            categoryId = try? c.decode(Double.self, forKey: .categoryId)
            day = try? c.decode(Double.self, forKey: .day)
            onPayday = try? c.decode(Bool.self, forKey: .onPayday)
            next = try? c.decode(String.self, forKey: .next)
            tag = try? c.decode(String.self, forKey: .tag)
            note = try? c.decode(String.self, forKey: .note)
            outsideBudget = try? c.decode(Bool.self, forKey: .outsideBudget)
        }
    }

    nonisolated private struct Lossy<T: Decodable>: Decodable {
        let value: T?
        init(from decoder: Decoder) throws { value = try? T(from: decoder) }
    }
}
