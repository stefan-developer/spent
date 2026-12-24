import Foundation

/// A calendar month: what a period is named after (src/lib/format.ts, `Month`).
nonisolated struct Month: Hashable, Comparable {
    var year: Int
    /// 0–11, as on the web.
    var month: Int

    func adding(_ delta: Int) -> Month {
        let total = index + delta
        return Month(year: total / 12, month: total % 12)
    }

    /// Months as one running number, for comparing which comes first.
    var index: Int { year * 12 + month }

    static func < (a: Month, b: Month) -> Bool { a.index < b.index }
}

/// Local calendar days as "YYYY-MM-DD" strings, the format expenses are stored in.
/// Strings in this format sort and compare in date order.
nonisolated enum YMD {
    static var calendar: Calendar { Calendar.current }

    static func make(_ year: Int, _ month1: Int, _ day: Int) -> String {
        String(format: "%04d-%02d-%02d", year, month1, day)
    }

    static func from(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return make(c.year!, c.month!, c.day!)
    }

    static func today() -> String { from(.now) }

    /// (year, month 1–12, day)
    static func parts(_ ymd: String) -> (year: Int, month: Int, day: Int) {
        let p = ymd.split(separator: "-").map { Int($0) ?? 0 }
        return (p.count > 0 ? p[0] : 0, p.count > 1 ? p[1] : 1, p.count > 2 ? p[2] : 1)
    }

    /// Local midnight of that day.
    static func date(_ ymd: String) -> Date {
        let p = parts(ymd)
        return calendar.date(from: DateComponents(year: p.year, month: p.month, day: p.day)) ?? .now
    }

    static func addDays(_ ymd: String, _ n: Int) -> String {
        from(calendar.date(byAdding: .day, value: n, to: date(ymd)) ?? date(ymd))
    }

    /// Whole days from a to b.
    static func daysBetween(_ a: String, _ b: String) -> Int {
        calendar.dateComponents([.day], from: date(a), to: date(b)).day ?? 0
    }

    /// 1 = Sunday … 7 = Saturday
    static func weekday(_ ymd: String) -> Int {
        calendar.component(.weekday, from: date(ymd))
    }

    /// Number of days in a month (month 0–11).
    static func daysIn(_ m: Month) -> Int {
        let first = calendar.date(from: DateComponents(year: m.year, month: m.month + 1, day: 1))!
        return calendar.range(of: .day, in: .month, for: first)!.count
    }

    /// The first such day of the month after `ymd`; the last day in months that are shorter.
    static func monthly(_ day: Int, after ymd: String) -> String {
        let p = parts(ymd)
        let month = Month(year: p.year, month: p.month - 1)
        func inMonth(_ m: Month) -> String { make(m.year, m.month + 1, min(day, daysIn(m))) }
        return inMonth(month) > ymd ? inMonth(month) : inMonth(month.adding(1))
    }

    static func isValid(_ s: String) -> Bool {
        s.wholeMatch(of: /\d{4}-\d{2}-\d{2}/) != nil
    }
}
