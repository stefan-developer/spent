import Foundation

/// Number and date wording (src/lib/format.ts).
nonisolated enum Fmt {
    private static let numberFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "sr_Latn_RS")
        f.numberStyle = .decimal
        f.maximumFractionDigits = 0
        return f
    }()

    /// 12400 → "12.400"
    static func num(_ n: Int) -> String {
        numberFormatter.string(from: NSNumber(value: n)) ?? String(n)
    }

    static func num(_ n: Double) -> String { num(Int(n.rounded())) }

    /// 12400 → "12.400 din"
    static func din(_ n: Int) -> String { "\(num(n)) din" }
    static func din(_ n: Double) -> String { "\(num(n)) din" }

    /// 12400 → "12,4k", 900 → "900"
    static func compact(_ n: Int) -> String {
        guard abs(n) >= 1000 else { return num(n) }
        let rounded = (Double(n) / 100).rounded() / 10
        return (rounded == rounded.rounded() ? String(Int(rounded)) : String(rounded))
            .replacingOccurrences(of: ".", with: ",") + "k"
    }

    /// Chart axis ticks are halves of round numbers, so keep the second decimal: 1250 → "1,25k".
    static func tick(_ n: Double) -> String {
        guard n >= 1000 else { return num(n) }
        let k = (n / 10).rounded() / 100
        let s = k == k.rounded() ? String(Int(k)) : String(k)
        return s.replacingOccurrences(of: ".", with: ",") + "k"
    }

    static let monthsNom = ["Januar", "Februar", "Mart", "April", "Maj", "Jun", "Jul", "Avgust",
                            "Septembar", "Oktobar", "Novembar", "Decembar"]
    /// Locative: "u avgustu"
    static let monthsLoc = ["januaru", "februaru", "martu", "aprilu", "maju", "junu", "julu",
                            "avgustu", "septembru", "oktobru", "novembru", "decembru"]
    /// Genitive: "10. oktobra"
    static let monthsGen = ["januara", "februara", "marta", "aprila", "maja", "juna", "jula",
                            "avgusta", "septembra", "oktobra", "novembra", "decembra"]
    static let monthsShort = ["jan", "feb", "mar", "apr", "maj", "jun", "jul", "avg", "sep",
                              "okt", "nov", "dec"]
    /// Indexed by Calendar weekday (1 = Sunday).
    private static let weekdays = ["", "nedelja", "ponedeljak", "utorak", "sreda", "četvrtak",
                                   "petak", "subota"]

    /// "Danas" / "Juče" / "Sutra" / "petak, 29. avg"
    static func dayLabel(_ ymd: String) -> String {
        let today = YMD.today()
        if ymd == today { return "Danas" }
        if ymd == YMD.addDays(today, -1) { return "Juče" }
        if ymd == YMD.addDays(today, 1) { return "Sutra" }
        return "\(weekday(ymd)), \(shortDate(ymd))"
    }

    /// "petak"
    static func weekday(_ ymd: String) -> String { weekdays[YMD.weekday(ymd)] }

    /// "29. avg"
    static func shortDate(_ ymd: String) -> String {
        let p = YMD.parts(ymd)
        return "\(p.day). \(monthsShort[p.month - 1])"
    }

    /// "29. avg 2026."
    static func fullDate(_ ymd: String) -> String {
        let p = YMD.parts(ymd)
        return "\(p.day). \(monthsShort[p.month - 1]) \(p.year)."
    }

    /// "1 dan", "8 dana", "21 dan"
    static func days(_ n: Int) -> String {
        "\(n) \(n % 10 == 1 && n % 100 != 11 ? "dan" : "dana")"
    }
}
