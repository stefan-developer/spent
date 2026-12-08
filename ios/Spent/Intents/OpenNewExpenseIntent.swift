import AppIntents
import Observation

/// Hands a request from an intent to the app's screens. The intent runs in the app's
/// process, possibly before any screen exists, so the request waits here until RootView
/// picks it up.
@MainActor @Observable
final class IntentRouter {
    static let shared = IntentRouter()

    /// Set by "Novi trošak"; RootView opens the entry sheet and clears it.
    var wantsNewExpense = false
}

/// Opens Spent on a new expense: the Control Center button, the "+" in the widget, the
/// Action Button or a Shortcut. Built into the widget too, because controls and widget
/// buttons name their intent; it always runs in the app.
struct OpenNewExpenseIntent: AppIntent {
    static let title: LocalizedStringResource = "Novi trošak"
    static let description = IntentDescription("Otvara Spent na unosu novog troška.")
    static let supportedModes: IntentModes = .foreground

    @MainActor
    func perform() async throws -> some IntentResult {
        IntentRouter.shared.wantsNewExpense = true
        return .result()
    }
}
