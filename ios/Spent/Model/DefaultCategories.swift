import Foundation
import SwiftData

/// The web app's default set (src/db.ts, DEFAULT_CATEGORIES), except that Računi isn't blue
/// like Auto: the two are often neighbors in the bar on Pregled.
enum DefaultCategories {
    static let all: [(name: String, icon: String, color: ColorSlot)] = [
        ("Namirnice", "🛒", .orange),
        ("Dostava", "🛵", .red),
        ("Kafa i restorani", "☕", .yellow),
        ("Izlasci", "🍻", .magenta),
        ("Auto", "🚗", .blue),
        ("Prevoz", "🚌", .green),
        ("Stan", "🏠", .violet),
        ("Računi", "💡", .aqua),
        ("Pretplate", "📺", .violet),
        ("Sport", "🏋️", .green),
        ("Zdravlje", "💊", .aqua),
        ("Odeća", "👕", .magenta),
        ("Ostalo", "📦", .gray),
    ]

    private static let seededKey = "spent-seeded-defaults"

    /// On the very first launch, fills in the default categories. Runs once per install,
    /// like the web's `populate`, so deleting every category later doesn't bring them back.
    static func seedIfNeeded(_ context: ModelContext) {
        let defaults = SharedStore.defaults
        guard !defaults.bool(forKey: seededKey) else { return }
        defer { defaults.set(true, forKey: seededKey) }
        let existing = (try? context.fetchCount(FetchDescriptor<Category>())) ?? 0
        guard existing == 0 else { return }
        for (i, c) in all.enumerated() {
            context.insert(Category(name: c.name, icon: c.icon, color: c.color, order: i))
        }
        try? context.save()
    }
}
