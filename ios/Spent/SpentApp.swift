import SwiftData
import SwiftUI

@main
struct SpentApp: App {
    @State private var settings: SettingsStore

    init() {
        // before the settings are read: an older install's data moves into the shared container
        SharedStore.moveIntoGroupIfNeeded()
        _settings = State(initialValue: SettingsStore())
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(settings)
                // Serbian month and weekday names in system controls (the date picker)
                .environment(\.locale, Locale(identifier: "sr_Latn_RS"))
                .preferredColorScheme(.dark)
                .tint(.brand)
        }
        .modelContainer(SharedStore.container)
    }
}
