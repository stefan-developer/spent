import Foundation
import SwiftData

/// Where the data lives, so the widgets, Siri and Control Center see what the app sees:
/// the database and settings sit in the App Group container both processes can open.
///
/// A build without the App Group (some signing setups can't grant it) falls back to the
/// app's own storage: the app works as before, the widgets just have nothing to show.
nonisolated enum SharedStore {
    static let groupID = "group.io.github.stefan-developer.spent"

    /// The shared folder, or nil when this build has no App Group.
    static var groupURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)
    }

    /// Settings and small flags. Shared when the group exists, else the app's own.
    static var defaults: UserDefaults {
        groupURL != nil ? UserDefaults(suiteName: groupID) ?? .standard : .standard
    }

    /// SwiftData's default location, where builds before the widgets kept the database.
    private static var legacyStoreURL: URL {
        URL.applicationSupportDirectory.appending(path: "default.store")
    }

    private static var storeURL: URL {
        groupURL?.appending(path: "Spent.store") ?? legacyStoreURL
    }

    private static var schema: Schema { Schema([Category.self, Expense.self, Recurring.self]) }

    /// The app's container (also for Siri and Shortcuts, which run in the app's process).
    /// The widget uses `widgetContainer()`.
    @MainActor static let container: ModelContainer = {
        moveIntoGroupIfNeeded()
        do {
            return try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: storeURL))
        } catch {
            fatalError("Spent: can't open the database: \(error)")
        }
    }()

    /// For the widget: the shared database, or nil when there isn't one to read.
    @MainActor static func widgetContainer() -> ModelContainer? {
        guard let url = groupURL?.appending(path: "Spent.store"),
              FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try? ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url))
    }

    // MARK: - One-time move from the app's own storage

    /// The first launch with the App Group carries the existing database and settings
    /// over, so nothing is lost. Only the app does this; the widget never touches them.
    /// Runs before anything reads settings or opens the database; repeating it is harmless.
    static func moveIntoGroupIfNeeded() {
        guard Bundle.main.bundleURL.pathExtension == "app", let group = groupURL else { return }
        let fm = FileManager.default
        let target = group.appending(path: "Spent.store")
        if !fm.fileExists(atPath: target.path), fm.fileExists(atPath: legacyStoreURL.path) {
            // SQLite keeps the store in up to three files; they move together
            for suffix in ["", "-wal", "-shm"] {
                let from = URL(fileURLWithPath: legacyStoreURL.path + suffix)
                let to = URL(fileURLWithPath: target.path + suffix)
                if fm.fileExists(atPath: from.path) { try? fm.moveItem(at: from, to: to) }
            }
        }
        let shared = defaults
        for key in ["spent-settings", "spent-seeded-defaults"] where shared.object(forKey: key) == nil {
            if let value = UserDefaults.standard.object(forKey: key) { shared.set(value, forKey: key) }
        }
    }
}
