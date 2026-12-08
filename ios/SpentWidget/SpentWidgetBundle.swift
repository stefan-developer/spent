import AppIntents
import SwiftUI
import WidgetKit

/// Everything Spent puts outside the app: the spending widget and the Control Center button.
@main
struct SpentWidgetBundle: WidgetBundle {
    var body: some Widget {
        SpendWidget()
        NewExpenseControl()
    }
}

/// "Novi trošak" in Control Center, on the Lock Screen or the Action Button: opens the
/// app straight on the entry sheet.
struct NewExpenseControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "io.github.stefan-developer.spent.new-expense") {
            ControlWidgetButton(action: OpenNewExpenseIntent()) {
                Label("Novi trošak", systemImage: "plus.circle.fill")
            }
        }
        .displayName("Novi trošak")
        .description("Otvara Spent na unosu novog troška.")
    }
}
