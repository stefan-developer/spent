import Foundation

/// How time is cut into periods (src/lib/period.ts, plus the weekend rule): calendar months
/// (the 1st to the last day) or salary to salary (payday to the day before the next one). A
/// period is identified by the Month it's named after — the month itself, or the month the
/// salary is for — so expenses (plain dates) never change, only the window.
nonisolated struct PeriodCfg: Equatable {
    var salary: Bool
    /// First day of every period: 1, or the payday (clamped in short months).
    var day: Int
    /// The salary for month M arrives in month M + lag (0 or 1).
    var lag: Int
    /// A payday on a Saturday or Sunday arrives the Friday before.
    var beforeWeekend = false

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
    /// With `beforeWeekend` this can fall in the month before: the 1st on a Sunday → Friday the 30th.
    private func startDay(_ p: Month) -> String {
        let m = p.adding(lag)
        let start = YMD.make(m.year, m.month + 1, min(day, YMD.daysIn(m)))
        guard beforeWeekend else { return start }
        switch YMD.weekday(start) {
        case 7: return YMD.addDays(start, -1)
        case 1: return YMD.addDays(start, -2)
        default: return start
        }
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
        if ymd < startDay(p) { return p.adding(-1) }
        // the next one may have started already, at the very end of this month
        return ymd >= startDay(p.adding(1)) ? p.adding(1) : p
    }

    var current: Month { period(of: YMD.today()) }

    /// Where a new entry lands by default: today, or inside the period on screen.
    func defaultDate(for p: Month) -> String { range(p).clampedToday }

    /// How far forward the period switcher goes: always one period past now (to enter
    /// ahead), further only as far as entries exist.
    func furthest(lastDate: String?) -> Month {
        let ahead = current.adding(1)
        guard let lastDate else { return ahead }
        return max(ahead, period(of: lastDate))
    }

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

    /// The days of `previous` to compare this range with: as many as have passed here, so an
    /// unfinished month is measured against the same days of the last one. All of them once
    /// this range is over.
    func sameDays(of previous: DayRange) -> DayRange {
        guard daysLeft != nil else { return previous }
        let end = min(YMD.addDays(previous.start, elapsedDays - 1), previous.end)
        return DayRange(start: previous.start, end: end, days: YMD.daysBetween(previous.start, end) + 1)
    }

    /// Over, and with entries from its first week on: only such a period shows what a whole one
    /// costs. The running one doesn't yet, nor does the one the first entry ever came late in.
    func isWhole(since firstEntry: String) -> Bool {
        end < YMD.today() && firstEntry <= YMD.addDays(start, 6)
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

    /// "Oktobarska" (month 0–11)
    static func salaryAdj(_ month: Int) -> String {
        let a = adj[month]
        return a.prefix(1).uppercased() + a.dropFirst() + "a"
    }

    /// "Oktobarska plata"
    static func salaryName(_ p: Month) -> String { salaryAdj(p.month) + " plata" }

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

// MARK: - Spans: a category seen by week, period or year

/// How far a category page looks: Monday–Sunday, one period (month or salary), or a calendar year.
nonisolated enum Span: Hashable, CaseIterable {
    case week, month, year
}

nonisolated extension PeriodCfg {
    /// The week, period or calendar year that ymd falls in.
    func spanRange(_ span: Span, _ ymd: String) -> DayRange {
        switch span {
        case .month:
            return range(period(of: ymd))
        case .year:
            let year = String(ymd.prefix(4))
            let start = "\(year)-01-01", end = "\(year)-12-31"
            return DayRange(start: start, end: end, days: YMD.daysBetween(start, end) + 1)
        case .week:
            let start = YMD.addDays(ymd, -((YMD.weekday(ymd) + 5) % 7)) // days back to Monday
            return DayRange(start: start, end: YMD.addDays(start, 6), days: 7)
        }
    }

    /// The span just before (-1) or after (+1) r.
    func spanStep(_ span: Span, _ r: DayRange, _ dir: Int) -> DayRange {
        spanRange(span, dir < 0 ? YMD.addDays(r.start, -1) : YMD.addDays(r.end, 1))
    }

    /// Switching from r (looked at through the day `at`) to another span: the span holding
    /// that day, unless it hangs mostly outside r (November → the week of Mon 30 Nov), then
    /// its neighbour inside r. Returns the day to look at from then on; `at` itself when it
    /// still fits, so November → Godina → Mesec comes back to November.
    func switchSpan(to: Span, from r: DayRange, at: String) -> String {
        var range = spanRange(to, at)
        if at != YMD.today() && Self.overlapDays(range, r) * 2 < min(range.days, r.days) {
            range = spanStep(to, range, at >= r.end ? -1 : 1)
        }
        return range.contains(at) ? at : range.clampedToday
    }

    private static func overlapDays(_ a: DayRange, _ b: DayRange) -> Int {
        let start = max(a.start, b.start), end = min(a.end, b.end)
        return start > end ? 0 : YMD.daysBetween(start, end) + 1
    }

    /// After "Potrošeno" / "Nema troškova": "ove nedelje", "u oktobru", "od oktobarske plate", "u 2025."…
    func spanPhrase(_ span: Span, _ r: DayRange) -> String {
        let today = YMD.today()
        switch span {
        case .month:
            return phrase(period(of: r.start))
        case .year:
            return r.start.prefix(4) == today.prefix(4) ? "ove godine" : "u \(r.start.prefix(4))."
        case .week:
            let thisWeek = spanRange(.week, today).start
            if r.start == thisWeek { return "ove nedelje" }
            if r.start == YMD.addDays(thisWeek, -7) { return "prošle nedelje" }
            if r.start == YMD.addDays(thisWeek, 7) { return "sledeće nedelje" }
            return r.label
        }
    }

    /// The span before r, after "nego": "u septembru", "u 2024."… One still under way is compared
    /// by the same day (`DayRange.sameDays`): "u isto vreme prošlog meseca".
    func spanPrevPhrase(_ span: Span, _ r: DayRange) -> String {
        guard r.contains(YMD.today()) else {
            switch span {
            case .month: return prevPhrase(period(of: r.start))
            case .year: return "u \(YMD.parts(r.start).year - 1)."
            case .week: return "prethodne nedelje"
            }
        }
        switch span {
        case .month: return "u isto vreme \(salary ? "prošle plate" : "prošlog meseca")"
        case .year: return "u isto vreme prošle godine"
        case .week: return "u isto vreme prošle nedelje"
        }
    }
}
