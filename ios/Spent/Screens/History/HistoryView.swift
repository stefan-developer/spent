import SwiftData
import SwiftUI

/// Istorija (src/screens/History.tsx): the period's expenses day by day, with search and
/// category and tag filters. The period is the one Pregled shows.
struct HistoryView: View {
    @Binding var month: Month
    var onEdit: (Expense) -> Void

    @Environment(SettingsStore.self) private var settings
    @Query(sort: \Category.order) private var categories: [Category]
    @Query private var expenses: [Expense]

    @State private var query = ""
    @State private var categoryFilter: PersistentIdentifier?
    @State private var tagFilter: String?

    var body: some View {
        let cfg = settings.periodCfg
        let range = cfg.range(month)
        let list = expenses.filter { range.contains($0.date) }
        let filtered = filter(list)
        let groups = Self.byDay(filtered)
        let total = filtered.reduce(0) { $0 + $1.amount }

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    filters(tags: Self.topTags(list))

                    if list.isEmpty {
                        EmptyCard(systemImage: "calendar",
                                  title: "Nema troškova u ovom \(cfg.salary ? "periodu" : "mesecu")")
                    } else if filtered.isEmpty {
                        EmptyCard(systemImage: "magnifyingglass", title: "Ništa nije pronađeno",
                                  detail: "Probaj drugu pretragu ili filter")
                    }

                    ForEach(groups, id: \.day) { group in
                        DaySection(day: group.day, expenses: group.items, onEdit: onEdit)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, .tabBottom)
            }
            .background { Backdrop() }
            .navigationTitle("Istorija")
            .navigationSubtitle("\(cfg.title(month)) · \(Fmt.din(total))")
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "Pretraži beleške i kategorije")
            .toolbar {
                StepperToolbar(prevLabel: cfg.prevLabel, nextLabel: cfg.nextLabel,
                               canNext: month < cfg.furthest(lastDate: expenses.map(\.date).max()),
                               onPrev: { month = month.adding(-1) },
                               onNext: { month = month.adding(1) })
            }
            .sensoryFeedback(.selection, trigger: month)
        }
    }

    private func filters(tags: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ChipRow {
                Chip(title: "Sve", selected: categoryFilter == nil) { categoryFilter = nil }
                ForEach(categories) { c in
                    let active = categoryFilter == c.persistentModelID
                    Chip(title: c.name, categoryIcon: c.icon, selected: active, tint: c.color.color,
                         compact: true) {
                        categoryFilter = active ? nil : c.persistentModelID
                    }
                }
            }
            if !tags.isEmpty {
                ChipRow {
                    ForEach(tags, id: \.self) { t in
                        let active = tagFilter?.lowercased() == t.lowercased()
                        Chip(title: "#\(t)", selected: active, compact: true) {
                            tagFilter = active ? nil : t
                        }
                    }
                }
            }
        }
        .sensoryFeedback(.selection, trigger: categoryFilter)
        .sensoryFeedback(.selection, trigger: tagFilter)
    }

    /// The search matches notes, tags and category names; filters narrow it further.
    private func filter(_ list: [Expense]) -> [Expense] {
        let needle = query.trimmingCharacters(in: .whitespaces).lowercased()
        return list.filter { e in
            if let categoryFilter, e.category?.persistentModelID != categoryFilter { return false }
            if let tagFilter, (e.tag?.lowercased() ?? "") != tagFilter.lowercased() { return false }
            guard !needle.isEmpty else { return true }
            return e.note?.lowercased().contains(needle) == true
                || e.tag?.lowercased().contains(needle) == true
                || e.category?.name.lowercased().contains(needle) == true
        }
    }

    /// Tags used in the period, most used first (max 10).
    private static func topTags(_ list: [Expense]) -> [String] {
        var stats: [String: (display: String, count: Int, first: Int)] = [:]
        for (i, e) in list.enumerated() {
            guard let t = e.tag else { continue }
            let key = t.lowercased()
            if let s = stats[key] { stats[key] = (s.display, s.count + 1, s.first) }
            else { stats[key] = (t, 1, i) }
        }
        return stats.values
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.first < $1.first }
            .prefix(10)
            .map(\.display)
    }

    /// Newest day first; within a day newest entry first.
    static func byDay(_ list: [Expense]) -> [(day: String, items: [Expense])] {
        var groups: [(day: String, items: [Expense])] = []
        for e in list.sorted(by: Expense.newestFirst) {
            if groups.last?.day == e.date { groups[groups.count - 1].items.append(e) }
            else { groups.append((e.date, [e])) }
        }
        return groups
    }
}

/// One day: its label and total, then its expenses in a card. Tap one to edit it.
private struct DaySection: View {
    let day: String
    let expenses: [Expense]
    var onEdit: (Expense) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(Fmt.dayLabel(day)).font(.subheadline.weight(.semibold))
                Spacer()
                Text(Fmt.din(expenses.reduce(0) { $0 + $1.amount }))
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.ink3)
            }
            .padding(.horizontal, 4)
            .padding(.top, 4)
            ExpenseCard(expenses: expenses, onEdit: onEdit)
        }
    }
}

/// Expenses in a card, hairlines between them, with a heading if you like. Tap one to edit it.
struct ExpenseCard: View {
    var title: String?
    let expenses: [Expense]
    var showDay = false
    var noteAsTitle = false
    var onEdit: (Expense) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title {
                Text(title).font(.headline).padding(.top, 12)
            }
            ForEach(Array(expenses.enumerated()), id: \.element.persistentModelID) { i, e in
                if i > 0 { Divider().overlay(.white.opacity(0.07)) }
                Button { onEdit(e) } label: {
                    ExpenseRow(expense: e, showDay: showDay, noteAsTitle: noteAsTitle)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.surface, in: .rect(cornerRadius: 24))
    }
}
