import SwiftData
import SwiftUI
import WidgetKit

enum AppTab: Hashable {
    case home, history, stats, more
}

/// What the entry sheet opens with.
struct EntryRequest: Identifiable {
    let id = UUID()
    var editing: Expense?
    /// For new entries: today, or a day in the period on screen.
    var defaultDate: String
    /// For new entries from a category's page; else the last one used.
    var defaultCategory: Category?
}

struct RootView: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase

    @State private var tab: AppTab = .home
    @State private var month = PeriodCfg.calendar.current
    @State private var entry: EntryRequest?
    @State private var toast: Toast?
    @State private var addTarget = AddTarget()
    private let router = IntentRouter.shared

    var body: some View {
        TabView(selection: $tab) {
            Tab("Pregled", systemImage: "house.fill", value: AppTab.home) {
                HomeView(month: $month, onEdit: openEdit, onSeeAll: { tab = .history })
            }
            Tab("Istorija", systemImage: "clock.arrow.trianglehead.counterclockwise.rotate.90", value: AppTab.history) {
                HistoryView(month: $month, onEdit: openEdit)
            }
            Tab("Statistika", systemImage: "chart.bar.fill", value: AppTab.stats) {
                StatsView(onEdit: openEdit)
            }
            Tab("Još", systemImage: "ellipsis", value: AppTab.more) {
                MoreView(showToast: show)
            }
        }
        .environment(addTarget)
        .overlay(alignment: .bottomTrailing) {
            AddButton(action: openNew)
                .padding(.trailing, 20)
                .padding(.bottom, 62)
                .ignoresSafeArea(.keyboard) // stays put; the keyboard covers it
        }
        .sheet(item: $entry) { request in
            EntryView(request: request, onDone: show)
        }
        .toast($toast)
        .onChange(of: settings.periodCfg) { old, new in
            // Mesec ↔ Plata (or a new payday) keeps the same stretch of time on screen
            month = old.remap(month, to: new)
        }
        .task {
            DefaultCategories.seedIfNeeded(context)
            month = settings.periodCfg.current
            #if DEBUG
            DebugLaunch.run(context: context, settings: settings, show: show)
            #endif
            openRequestedEntry() // the app may have been launched for it
        }
        .onChange(of: router.wantsNewExpense) { _, wants in
            if wants { openRequestedEntry() }
        }
        .onChange(of: scenePhase) { _, phase in
            // widgets are only seen outside the app: bring them up to date on the way out
            if phase == .background { WidgetCenter.shared.reloadAllTimelines() }
        }
    }

    /// "Novi trošak" from Control Center, the widget or a Shortcut.
    private func openRequestedEntry() {
        guard router.wantsNewExpense else { return }
        router.wantsNewExpense = false
        entry = EntryRequest(defaultDate: YMD.today())
    }

    private func openNew() {
        // on a category's page: into that category, in the stretch on screen
        if let category = addTarget.category, category.modelContext != nil, !category.isDeleted {
            entry = EntryRequest(defaultDate: addTarget.date, defaultCategory: category)
            return
        }
        // from Pregled and Istorija a new entry lands in the period on screen
        let date = tab == .home || tab == .history
            ? settings.periodCfg.defaultDate(for: month)
            : YMD.today()
        entry = EntryRequest(defaultDate: date)
    }

    private func openEdit(_ expense: Expense) {
        entry = EntryRequest(editing: expense, defaultDate: expense.date)
    }

    private func show(_ message: String) {
        toast = Toast(message: message)
    }
}

/// The prominent accent glass "+" floating above the tab bar.
private struct AddButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(.onBrand)
                .frame(width: 42, height: 42)
        }
        .buttonStyle(.glassProminent)
        .buttonBorderShape(.circle)
        .tint(.brand)
        .accessibilityLabel("Novi trošak")
    }
}
