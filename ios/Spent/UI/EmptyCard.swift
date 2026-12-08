import SwiftUI

/// "Nothing here" inside a card: an accent icon in a soft circle, a line, and an optional hint.
struct EmptyCard: View {
    let systemImage: String
    let title: String
    var detail: String?

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: systemImage)
                .font(.system(size: 24))
                .foregroundStyle(.brand)
                .frame(width: 56, height: 56)
                .background(.brand.opacity(0.12), in: .circle)
                .padding(.bottom, 8)
            Text(title)
                .font(.subheadline.weight(.medium))
                .multilineTextAlignment(.center)
            if let detail {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.ink3)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .card()
    }
}

/// Previous / next buttons in the navigation bar, for months, salaries, weeks or years.
struct StepperToolbar: ToolbarContent {
    let prevLabel: String
    let nextLabel: String
    let canNext: Bool
    let onPrev: () -> Void
    let onNext: () -> Void

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button(prevLabel, systemImage: "chevron.left", action: onPrev)
            Button(nextLabel, systemImage: "chevron.right", action: onNext)
                .disabled(!canNext)
        }
    }
}

extension PeriodCfg {
    var prevLabel: String { salary ? "Prethodna plata" : "Prethodni mesec" }
    var nextLabel: String { salary ? "Sledeća plata" : "Sledeći mesec" }
}

/// Opens a category's page from a row: the category, and the day to look at first.
struct CategoryRoute: Hashable {
    let category: Category
    let at: String
}
