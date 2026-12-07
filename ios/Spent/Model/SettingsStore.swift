import Foundation
import Observation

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

/// App settings (src/lib/settings.ts), kept in UserDefaults as one JSON value.
nonisolated struct Settings: Codable, Equatable {
    var monthlyBudget: Int?
    /// Once set, Pregled gets the Mesec / Plata switch (phase 3).
    var salary: Salary?
    var view: View?

    enum View: String, Codable { case month, salary }
}

@Observable
final class SettingsStore {
    private static let key = "spent-settings"

    private(set) var value: Settings

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode(Settings.self, from: data) {
            value = decoded
        } else {
            value = Settings()
        }
    }

    func update(_ change: (inout Settings) -> Void) {
        change(&value)
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }

    /// How time is cut into periods right now.
    var periodCfg: PeriodCfg {
        if let salary = value.salary, value.view == .salary {
            return PeriodCfg(salary: true, day: salary.day, lag: salary.forPrevMonth ? 1 : 0)
        }
        return .calendar
    }
}
