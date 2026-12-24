import Foundation
import SwiftData

/// The web app's JSON backup (src/lib/backup.ts). Files go both ways: a backup saved in the
/// web app imports here, and one exported here imports into the web app.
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
        var expRecords: [ExpenseRecord] = []
        for e in expenses {
            guard let c = e.category, let catId = ids[c.persistentModelID] else { continue }
            expRecords.append(ExpenseRecord(
                id: expRecords.count + 1, amount: e.amount, categoryId: catId, date: e.date,
                tag: e.tag, note: e.note,
                createdAt: Int64((e.createdAt.timeIntervalSince1970 * 1000).rounded())))
        }

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let file = File(exportedAt: iso.string(from: .now), monthlyBudget: settings.monthlyBudget,
                        salary: settings.salary, categories: catRecords, expenses: expRecords)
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
        for c in try context.fetch(FetchDescriptor<Category>()) { context.delete(c) }

        var byId: [Double: Category] = [:]
        for c in cats where byId[c.id] == nil {
            let model = Category(name: c.name, icon: c.icon, color: c.color, budget: c.budget, order: c.order)
            context.insert(model)
            byId[c.id] = model
        }
        for e in exps {
            let tag = e.tag?.trimmingCharacters(in: .whitespacesAndNewlines)
            let note = e.note?.trimmingCharacters(in: .whitespacesAndNewlines)
            context.insert(Expense(
                amount: Int(e.amount!.rounded()),
                category: byId[e.categoryId!]!,
                date: e.date!,
                tag: tag.flatMap { $0.isEmpty ? nil : String($0.prefix(24)) },
                note: note.flatMap { $0.isEmpty ? nil : $0 },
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

        enum CodingKeys: CodingKey { case app, monthlyBudget, salary, categories, expenses }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            app = try? c.decode(String.self, forKey: .app)
            monthlyBudget = try? c.decode(Double.self, forKey: .monthlyBudget)
            salary = try? c.decode(RawSalary.self, forKey: .salary)
            categories = try? c.decode([Lossy<RawCategory>].self, forKey: .categories)
            expenses = try? c.decode([Lossy<RawExpense>].self, forKey: .expenses)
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

        enum CodingKeys: CodingKey { case id, amount, categoryId, date, tag, note, createdAt }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try? c.decode(Double.self, forKey: .id)
            amount = try? c.decode(Double.self, forKey: .amount)
            categoryId = try? c.decode(Double.self, forKey: .categoryId)
            date = try? c.decode(String.self, forKey: .date)
            tag = try? c.decode(String.self, forKey: .tag)
            note = try? c.decode(String.self, forKey: .note)
            createdAt = try? c.decode(Double.self, forKey: .createdAt)
        }
    }

    nonisolated private struct Lossy<T: Decodable>: Decodable {
        let value: T?
        init(from decoder: Decoder) throws { value = try? T(from: decoder) }
    }
}
