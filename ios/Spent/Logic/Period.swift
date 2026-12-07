import Foundation

/// How time is cut into periods (src/lib/period.ts): calendar months (the 1st to the last
/// day) or salary to salary (payday to the day before the next one). A period is identified
/// by the Month it's named after — the month itself, or the month the salary is for — so
/// expenses (plain dates) never change, only the window.
nonisolated struct PeriodCfg: Equatable {
    var salary: Bool
    /// First day of every period: 1, or the payday (clamped in short months).
    var day: Int
    /// The salary for month M arrives in month M + lag (0 or 1).
    var lag: Int

    static let calendar = PeriodCfg(salary: false, day: 1, lag: 0)
}

/// A stretch of days, both ends inclusive.
nonisolated struct DayRange: Equatable {
    var start: String
    var end: String
    var days: Int

    func contains(_ ymd: String) -> Bool { ymd >= start && ymd <= end }
}

// MARK: - Periods

nonisolated extension PeriodCfg {
    private func startDay(_ p: Month) -> String {
        let m = p.adding(lag)
        return YMD.make(m.year, m.month + 1, min(day, YMD.daysIn(m)))
    }

    func range(_ p: Month) -> DayRange {
        let start = startDay(p)
        let next = startDay(p.adding(1))
        return DayRange(start: start, end: YMD.addDays(next, -1), days: YMD.daysBetween(start, next))
    }

    /// The period a date falls in.
    func period(of ymd: String) -> Month {
        let parts = YMD.parts(ymd)
        let p = Month(year: parts.year, month: parts.month - 1).adding(-lag)
        return ymd < range(p).start ? p.adding(-1) : p
    }

    var current: Month { period(of: YMD.today()) }

    /// Where a new entry lands by default: today, or inside the period on screen.
    func defaultDate(for p: Month) -> String { range(p).clampedToday }

    /// The same point in time through another cut: today if p is under way, else p's middle.
    func remap(_ p: Month, to other: PeriodCfg) -> Month {
        let r = range(p)
        let today = YMD.today()
        if r.contains(today) { return other.period(of: today) }
        return other.period(of: YMD.addDays(r.start, r.days / 2))
    }
}

nonisolated extension DayRange {
    /// Days up to and including today: 0 for a future period, all of them for a past one.
    var elapsedDays: Int {
        let today = YMD.today()
        if today < start { return 0 }
        if today > end { return days }
        return YMD.daysBetween(start, today) + 1
    }

    /// Days until the next period begins (1 = tomorrow); nil unless the range is under way.
    var daysLeft: Int? {
        let today = YMD.today()
        return contains(today) ? YMD.daysBetween(today, end) + 1 : nil
    }

    /// Today if it falls in the range, else the nearer end.
    var clampedToday: String {
        let today = YMD.today()
        return today < start ? start : today > end ? end : today
    }

    /// "10. okt – 9. nov", "7. – 13. dec"; years only where they aren't this one.
    var label: String {
        let thisYear = YMD.parts(YMD.today()).year
        let s = YMD.parts(start)
        let e = YMD.parts(end)
        func short(_ p: (year: Int, month: Int, day: Int), withYear: Bool) -> String {
            "\(p.day). \(Fmt.monthsShort[p.month - 1])" + (withYear ? " \(p.year)." : "")
        }
        let endLabel = short(e, withYear: e.year != thisYear)
        if s.year == e.year && s.month == e.month { return "\(s.day). – \(endLabel)" }
        return "\(short(s, withYear: s.year != e.year && s.year != thisYear)) – \(endLabel)"
    }
}

// MARK: - Labels

nonisolated extension PeriodCfg {
    /// "oktobarsk" + a plata / e plate / u platu
    private static let adj = ["januarsk", "februarsk", "martovsk", "aprilsk", "majsk", "junsk",
                              "julsk", "avgustovsk", "septembarsk", "oktobarsk", "novembarsk",
                              "decembarsk"]

    /// " 2025." for a period outside this year's run, else "".
    func yearSuffix(_ p: Month) -> String {
        p.year == current.year ? "" : " \(p.year)."
    }

    /// "Oktobarska plata"
    static func salaryName(_ p: Month) -> String {
        let a = adj[p.month]
        return a.prefix(1).uppercased() + a.dropFirst() + "a plata"
    }

    /// "Oktobar" / "Oktobarska plata"
    func name(_ p: Month) -> String {
        salary ? Self.salaryName(p) : Fmt.monthsNom[p.month]
    }

    /// The name plus the year when it isn't this one.
    func title(_ p: Month) -> String { name(p) + yearSuffix(p) }

    /// After "Potrošeno": "u oktobru" / "od oktobarske plate".
    func phrase(_ p: Month) -> String {
        (salary ? "od \(Self.adj[p.month])e plate" : "u \(Fmt.monthsLoc[p.month])") + yearSuffix(p)
    }

    /// After "za" / "u": "oktobar" / "oktobarsku platu".
    func accusative(_ p: Month) -> String {
        (salary ? "\(Self.adj[p.month])u platu" : Fmt.monthsNom[p.month].lowercased()) + yearSuffix(p)
    }

    /// The period before p, after "nego": "u septembru" / "od prošle plate".
    func prevPhrase(_ p: Month) -> String {
        salary ? "od prošle plate" : "u \(Fmt.monthsLoc[p.adding(-1).month])"
    }
}
