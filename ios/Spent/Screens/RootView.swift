import SwiftData
import SwiftUI

enum AppTab: Hashable {
    case home, history, stats, more
}

/// What the entry sheet opens with.
struct EntryRequest: Identifiable {
    let id = UUID()
    var editing: Expense?
    /// For new entries: today, or a day in the period on screen.
    var defaultDate: String
    /// For new entries from a category's page (phase 2); else the last one used.
    var defaultCategory: Category?
}

struct RootView: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(\.modelContext) private var context

    @State private var tab: AppTab = .home
    @State private var month = PeriodCfg.calendar.current
    @State private var entry: EntryRequest?
    @State private var toast: Toast?

    var body: some View {
        TabView(selection: $tab) {
            Tab("Pregled", systemImage: "house.fill", value: AppTab.home) {
                HomeView(month: $month, onEdit: openEdit, onSeeAll: { tab = .history })
            }
            Tab("Istorija", systemImage: "clock.arrow.trianglehead.counterclockwise.rotate.90", value: AppTab.history) {
                ComingSoonView(title: "Istorija", systemImage: "clock.arrow.trianglehead.counterclockwise.rotate.90",
                               detail: "Pretraga, filteri i troškovi po danima stižu u sledećoj fazi.")
            }
            Tab("Statistika", systemImage: "chart.bar.fill", value: AppTab.stats) {
                ComingSoonView(title: "Statistika", systemImage: "chart.bar.fill",
                               detail: "Grafikoni, top kategorije i oznake stižu u sledećoj fazi.")
            }
            Tab("Još", systemImage: "ellipsis", value: AppTab.more) {
                MoreView(showToast: show)
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .overlay(alignment: .bottomTrailing) {
            AddButton(action: openNew)
                .padding(.trailing, 20)
                .padding(.bottom, 62)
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
        }
    }

    private func openNew() {
        // from Pregled (and later Istorija) a new entry lands in the period on screen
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

/// The prominent lime glass "+" floating above the tab bar.
private struct AddButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(.onLime)
                .frame(width: 42, height: 42)
        }
        .buttonStyle(.glassProminent)
        .buttonBorderShape(.circle)
        .tint(.lime)
        .accessibilityLabel("Novi trošak")
    }
}

/// Placeholder for the tabs that come in later phases.
struct ComingSoonView: View {
    let title: String
    let systemImage: String
    let detail: String

    var body: some View {
        NavigationStack {
            ContentUnavailableView(title, systemImage: systemImage, description: Text(detail))
                .background(.black)
                .navigationTitle(title)
        }
    }
}
