#if DEBUG
import Foundation
import SwiftData

/// Debug-only launch arguments, for trying the app in the simulator from the command line:
///
///     xcrun simctl launch booted io.github.stefan-developer.spent -importBackup /path/backup.json
///     xcrun simctl launch booted io.github.stefan-developer.spent -exportBackup /path/out.json
///
/// Import goes through the same code as Još → Uvezi backup.
enum DebugLaunch {
    static func run(context: ModelContext, settings: SettingsStore, show: (String) -> Void) {
        let defaults = UserDefaults.standard
        if let path = defaults.string(forKey: "importBackup") {
            do {
                let data = try Data(contentsOf: URL(fileURLWithPath: path))
                let result = try Backup.importData(data, into: context, settings: settings)
                show("Uvezeno: \(result.expenses) troškova")
            } catch {
                show(error.localizedDescription)
            }
        }
        if let path = defaults.string(forKey: "exportBackup") {
            if let data = try? Backup.export(context, settings: settings.value) {
                try? data.write(to: URL(fileURLWithPath: path))
            }
        }
    }
}
#endif
