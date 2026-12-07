import SwiftUI

/// Mesec ↔ Plata: which window the app looks through. Shown once a payday is set.
struct PeriodToggle: View {
    @Environment(SettingsStore.self) private var settings

    var body: some View {
        Picker("Prikaz", selection: Binding(
            get: { settings.value.view ?? .month },
            set: { view in settings.update { $0.view = view } })
        ) {
            Text("Mesec").tag(Settings.View.month)
            Text("Plata").tag(Settings.View.salary)
        }
        .pickerStyle(.segmented)
        .fixedSize()
        .sensoryFeedback(.selection, trigger: settings.value.view)
    }
}
