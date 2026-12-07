import SwiftData
import SwiftUI

@main
struct SpentApp: App {
    @State private var settings = SettingsStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(settings)
                // Serbian month and weekday names in system controls (the date picker)
                .environment(\.locale, Locale(identifier: "sr_Latn_RS"))
                .preferredColorScheme(.dark)
                .tint(.lime)
        }
        .modelContainer(for: [Category.self, Expense.self])
    }
}
