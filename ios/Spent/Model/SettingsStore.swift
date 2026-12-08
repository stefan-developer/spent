import Foundation
import Observation
import WidgetKit

/// Payday, for salary-to-salary periods.
nonisolated struct Salary: Codable, Equatable {
    /// 1–31; short months use their last day.
    var day: Int
    /// The salary arriving in November is the October one.
    var forPrevMonth: Bool

    /// Mirrors the web's `parseSalary`: only a whole day between 1 and 31 counts.
    static func parse(day: Double?, forPrevMonth: Bool?) -> Salary? {
        guard let day, day == day.rounded(), (1...31).contains(day) else { return nil }
        return Salary(day: Int(day), forPrevMonth: forPrevMonth == true)
    }
}

/// App settings (src/lib/settings.ts), kept in the shared UserDefaults as one JSON value.
nonisolated struct Settings: Codable, Equatable {
    var monthlyBudget: Int?
    /// Once set, Pregled gets the Mesec / Plata switch.
    var salary: Salary?
    var view: View?

    enum View: String, Codable { case month, salary }

    static let key = "spent-settings"

    /// The saved settings (the widget reads them this way too).
    static func load() -> Settings {
        guard let data = SharedStore.defaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode(Settings.self, from: data) else { return Settings() }
        return decoded
    }

    /// How time is cut into periods right now.
    var periodCfg: PeriodCfg {
        if let salary, view == .salary {
            return PeriodCfg(salary: true, day: salary.day, lag: salary.forPrevMonth ? 1 : 0)
        }
        return .calendar
    }
}

@Observable
final class SettingsStore {
    private(set) var value: Settings

    init() {
        value = Settings.load()
    }

    func update(_ change: (inout Settings) -> Void) {
        change(&value)
        if let data = try? JSONEncoder().encode(value) {
            SharedStore.defaults.set(data, forKey: Settings.key)
        }
        // the widgets cut periods and show the budget the same way
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// How time is cut into periods right now.
    var periodCfg: PeriodCfg { value.periodCfg }
}
