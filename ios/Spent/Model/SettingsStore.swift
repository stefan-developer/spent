import Foundation
import Observation
import WidgetKit

/// Payday, for salary-to-salary periods.
nonisolated struct Salary: Codable, Equatable {
    /// 1–31; short months use their last day.
    var day: Int
    /// The salary arriving in November is the October one.
    var forPrevMonth: Bool
    /// A payday on a Saturday or Sunday arrives the Friday before.
    var beforeWeekend = true

    /// How it cuts time into periods.
    var cfg: PeriodCfg {
        PeriodCfg(salary: true, day: day, lag: forPrevMonth ? 1 : 0, beforeWeekend: beforeWeekend)
    }

    /// Mirrors the web's `parseSalary`: only a whole day between 1 and 31 counts. The web has
    /// no weekend rule, so its backups get the default.
    static func parse(day: Double?, forPrevMonth: Bool?, beforeWeekend: Bool?) -> Salary? {
        guard let day, day == day.rounded(), (1...31).contains(day) else { return nil }
        return Salary(day: Int(day), forPrevMonth: forPrevMonth == true, beforeWeekend: beforeWeekend ?? true)
    }
}

nonisolated extension Salary {
    /// Settings saved before the weekend rule existed don't have it: they get the default too.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(day: try c.decode(Int.self, forKey: .day),
                  forPrevMonth: try c.decode(Bool.self, forKey: .forPrevMonth),
                  beforeWeekend: try c.decodeIfPresent(Bool.self, forKey: .beforeWeekend) ?? true)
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
        if let salary, view == .salary { return salary.cfg }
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
