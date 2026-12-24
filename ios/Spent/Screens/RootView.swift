import SwiftData
import SwiftUI
import WidgetKit

enum AppTab: Hashable {
    case home, history, stats, more
    /// The "+" beside the others: it opens a new entry instead of a page.
    case add
}

/// What the entry sheet opens with.
struct EntryRequest: Identifiable {
    let id = UUID()
    var editing: Expense?
    /// Changing what repeats every month, from Još, instead of an expense.
    var recurring: Recurring?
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
    /// The day the tabs were built for (see `startDay`).
    @State private var today = YMD.today()
    @State private var entry: EntryRequest?
    @State private var toast: Toast?
    @State private var addTarget = AddTarget()
    private let router = IntentRouter.shared

    var body: some View {
        TabView(selection: Binding(get: { tab }, set: { if $0 == .add { openNew() } else { tab = $0 } })) {
            Tab(value: AppTab.home) {
                HomeView(month: $month, showToast: show, onEdit: openEdit, onSeeAll: { tab = .history })
            } label: {
                TabLabel(title: "Pregled", icon: TabGlyph.ring)
            }
            Tab(value: AppTab.history) {
                HistoryView(month: $month, onEdit: openEdit)
            } label: {
                TabLabel(title: "Istorija", icon: TabGlyph.list)
            }
            Tab(value: AppTab.stats) {
                StatsView(onEdit: openEdit)
            } label: {
                TabLabel(title: "Statistika", icon: TabGlyph.bars)
            }
            Tab(value: AppTab.more) {
                MoreView(showToast: show)
            } label: {
                TabLabel(title: "Još", icon: TabGlyph.sliders)
            }
            if #available(iOS 27, *) {
                Tab(value: AppTab.add, role: .prominent) {
                    Color.black // never shown: choosing it opens the entry sheet
                } label: {
                    TabLabel(title: "Novi trošak", icon: TabGlyph.plus)
                }
            }
        }
        .id(today)
        .environment(addTarget)
        .overlay(alignment: .bottomTrailing) {
            // before iOS 27 a tab bar has no prominent tab, so "+" floats above it
            if #unavailable(iOS 27) {
                AddButton(action: openNew)
                    .padding(.trailing, 20)
                    .padding(.bottom, 62)
                    .ignoresSafeArea(.keyboard) // stays put; the keyboard covers it
            }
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
            enterRecurring()
            openRequestedEntry() // the app may have been launched for it
        }
        .onChange(of: router.wantsNewExpense) { _, wants in
            if wants { openRequestedEntry() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                startDay()
                enterRecurring()
            }
            // widgets are only seen outside the app: bring them up to date on the way out
            if phase == .background { WidgetCenter.shared.reloadAllTimelines() }
        }
    }

    /// Back in the app on another day, maybe in a new period (payday, the 1st): the tabs start
    /// over, as after a launch. On the same day everything stays where it was.
    private func startDay() {
        let now = YMD.today()
        guard now != today else { return }
        today = now
        month = settings.periodCfg.current
        addTarget = AddTarget() // a category's page left open is gone without giving "+" back
    }

    /// Monthly expenses that came due while the app was closed.
    private func enterRecurring() {
        let entered = Recurring.enterDue(context)
        if entered.count == 1, let e = entered.first {
            show("Upisano: \(e.note ?? e.category?.name ?? ""), \(Fmt.din(e.amount))")
        } else if entered.count > 1 {
            show("Upisani redovni troškovi: \(entered.count)")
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

private struct TabLabel: View {
    let title: String
    let icon: UIImage

    var body: some View {
        Label { Text(title) } icon: { Image(uiImage: icon) }
    }
}

extension CGFloat {
    /// Room under a tab's last card: more where "+" floats above the tab bar (before iOS 27).
    static var tabBottom: CGFloat {
        if #available(iOS 27, *) { 24 } else { 90 }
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
