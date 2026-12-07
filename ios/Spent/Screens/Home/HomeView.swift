import SwiftData
import SwiftUI

/// Pregled: the period's total, budget, spending by category and recent expenses.
struct HomeView: View {
    @Binding var month: Month
    var onEdit: (Expense) -> Void
    var onSeeAll: () -> Void

    @Environment(SettingsStore.self) private var settings
    @Query(sort: \Category.order) private var categories: [Category]
    @Query private var expenses: [Expense]

    var body: some View {
        let cfg = settings.periodCfg
        let summary = HomeSummary(month: month, cfg: cfg, categories: categories, expenses: expenses)

        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    TotalCard(month: month, cfg: cfg, summary: summary)
                    if let budget = settings.value.monthlyBudget, budget > 0 {
                        BudgetCard(total: summary.total, budget: budget)
                    }
                    if summary.count == 0 {
                        EmptyPeriodCard(salary: cfg.salary, ahead: summary.elapsed == 0)
                    }
                    if !summary.sums.isEmpty {
                        ByCategoryCard(summary: summary)
                    }
                    if !summary.budgets.isEmpty {
                        CategoryBudgetsCard(budgets: summary.budgets)
                    }
                    if !summary.recent.isEmpty {
                        RecentCard(expenses: summary.recent, onEdit: onEdit, onSeeAll: onSeeAll)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 90) // room for the floating +
                .animation(.snappy, value: month)
            }
            .background(.black)
            .navigationTitle(cfg.title(month))
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("Prethodni mesec", systemImage: "chevron.left") {
                        month = month.adding(-1)
                    }
                    Button("Sledeći mesec", systemImage: "chevron.right") {
                        month = month.adding(1)
                    }
                    .disabled(month >= furthest(cfg))
                }
            }
            .sensoryFeedback(.selection, trigger: month)
        }
    }

    /// Forward: always one period past now (to enter ahead), further only where entries exist.
    private func furthest(_ cfg: PeriodCfg) -> Month {
        let ahead = cfg.current.adding(1)
        guard let last = expenses.map(\.date).max() else { return ahead }
        return max(ahead, cfg.period(of: last))
    }
}

// MARK: - Cards

private struct TotalCard: View {
    let month: Month
    let cfg: PeriodCfg
    let summary: HomeSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(caption)
                .font(.footnote)
                .foregroundStyle(.ink2)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(Fmt.num(summary.total))
                    .font(.system(size: 48, weight: .bold))
                    .tracking(-1)
                    .contentTransition(.numericText(value: Double(summary.total)))
                Text("din")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.ink2)
            }
            .padding(.top, 6)
            if summary.showsDifference {
                let less = summary.difference < 0
                Label {
                    Text("\(Fmt.num(abs(summary.difference))) din \(less ? "manje" : "više") nego \(cfg.prevPhrase(month))")
                } icon: {
                    Image(systemName: less ? "chart.line.downtrend.xyaxis" : "chart.line.uptrend.xyaxis")
                }
                .font(.footnote.weight(.medium))
                .foregroundStyle(less ? .good : .danger)
                .padding(.top, 12)
            }
            if summary.average > 0 {
                Text("Prosečno \(Fmt.din(summary.average)) dnevno")
                    .font(.footnote)
                    .foregroundStyle(.ink2)
                    .padding(.top, 4)
            }
        }
        .card()
    }

    private var caption: String {
        guard cfg.salary else { return "Potrošeno \(cfg.phrase(month))" }
        guard let n = summary.daysToPayday else { return summary.range.label }
        let payday = n == 1
            ? "plata stiže sutra"
            : "plata za \(n) \(n % 10 == 1 && n % 100 != 11 ? "dan" : "dana")"
        return "\(summary.range.label) · \(payday)"
    }
}

private struct BudgetCard: View {
    let total: Int
    let budget: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Mesečni budžet").font(.subheadline.weight(.medium))
                Spacer()
                Text("\(Fmt.num(total)) / \(Fmt.num(budget)) din")
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(.ink2)
            }
            Meter(value: total, max: budget)
            if total > budget {
                Label("Preko budžeta za \(Fmt.num(total - budget)) din",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.danger)
            }
        }
        .card(padding: 16)
    }
}

private struct EmptyPeriodCard: View {
    let salary: Bool
    let ahead: Bool

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: "leaf.fill")
                .font(.system(size: 24))
                .foregroundStyle(.lime)
                .frame(width: 56, height: 56)
                .background(.lime.opacity(0.12), in: .circle)
                .padding(.bottom, 8)
            Text("Nema troškova u ovom \(salary ? "periodu" : "mesecu")")
                .font(.subheadline.weight(.medium))
            Text(ahead ? "Dodaj unapred pomoću + dugmeta" : "Dodaj prvi pomoću + dugmeta")
                .font(.caption)
                .foregroundStyle(.ink3)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .card()
    }
}

private struct ByCategoryCard: View {
    let summary: HomeSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Po kategorijama").font(.headline)
            ForEach(summary.sums) { s in
                CategoryBarRow(category: s.category, total: s.total, max: summary.maxCategory)
            }
        }
        .card()
    }
}

private struct CategoryBudgetsCard: View {
    let budgets: [HomeSummary.CategoryBudget]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Budžeti po kategorijama").font(.headline)
            ForEach(budgets) { b in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        CategoryTile(icon: b.category.icon, color: b.category.color)
                        Text(b.category.name)
                            .font(.subheadline.weight(.medium))
                            .lineLimit(1)
                        Spacer(minLength: 8)
                        if b.over {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.caption)
                                .foregroundStyle(.danger)
                        }
                        Text("\(Fmt.num(b.spent)) / \(Fmt.num(b.limit))")
                            .font(.footnote.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle(b.over ? .danger : .ink2)
                    }
                    Meter(value: b.spent, max: b.limit, hue: b.category.color.color)
                        .padding(.leading, 46)
                }
            }
        }
        .card()
    }
}

private struct RecentCard: View {
    let expenses: [Expense]
    var onEdit: (Expense) -> Void
    var onSeeAll: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Nedavno").font(.headline)
                Spacer()
                Button("Sve →", action: onSeeAll)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.lime)
            }
            ForEach(Array(expenses.enumerated()), id: \.element.persistentModelID) { i, e in
                if i > 0 { Divider().overlay(.white.opacity(0.07)) }
                Button { onEdit(e) } label: { ExpenseRow(expense: e, showDay: true) }
                    .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.surface, in: .rect(cornerRadius: 24))
    }
}
