import SwiftData
import SwiftUI

/// New category or editing one (src/components/CategoryEditor.tsx): name, icon from a
/// curated grid or any emoji typed in, one of the nine colors, optional monthly limit.
/// Deleting a category deletes its expenses, after asking.
struct CategoryEditor: View {
    let category: Category?
    var onDone: (String) -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var categories: [Category]

    @State private var name: String
    @State private var icon: String
    @State private var color: ColorSlot
    @State private var budget: String
    @State private var custom: String
    @State private var askDelete = false

    static let emojis = [
        "🛒", "🍔", "🍕", "🥡", "☕", "🍺", "🍷", "🎂",
        "🚌", "🚕", "⛽", "🚗", "🚲", "✈️", "🏖️", "🎫",
        "🏠", "💡", "💧", "🔥", "📶", "🛠️", "🧾", "📦",
        "💊", "🏥", "🦷", "🏋️", "⚽", "🎾", "💆", "💈",
        "👕", "👟", "👗", "💄", "🕶️", "💍", "🧴", "🧺",
        "🎁", "🎮", "🎬", "🎵", "📚", "🎓", "🎨", "🎰",
        "📱", "💻", "🎧", "⌚", "🖨️", "🔋", "🧸", "👶",
        "🐶", "🐱", "🪴", "❤️", "💸", "🏦", "💳", "⭐",
    ]

    init(category: Category?, onDone: @escaping (String) -> Void) {
        self.category = category
        self.onDone = onDone
        _name = State(initialValue: category?.name ?? "")
        _icon = State(initialValue: category?.icon ?? "🏷️")
        _color = State(initialValue: category?.color ?? .blue)
        _budget = State(initialValue: category?.budget.map(String.init) ?? "")
        // a typed-in emoji shows in its field; grid emoji and the web's glyph keys don't
        let typed = category.map { !Self.emojis.contains($0.icon) && CategoryIcon.symbol(for: $0.icon) == nil } ?? false
        _custom = State(initialValue: typed ? category!.icon : "")
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        EditorSheet(title: category == nil ? "Nova kategorija" : "Izmena kategorije",
                    canSave: !trimmedName.isEmpty, onSave: save) {
            // name, with a live preview of the icon and color
            HStack(spacing: 12) {
                CategoryIcon(icon: icon, color: color.color, size: 28)
                    .frame(width: 48, height: 48)
                    .background(color.color.opacity(0.18), in: .rect(cornerRadius: 16))
                TextField("Naziv kategorije", text: $name)
                    .font(.subheadline.weight(.medium))
                    .submitLabel(.done)
                    .padding(.horizontal, 16)
                    .frame(height: 48)
                    .background(.white.opacity(0.05), in: .rect(cornerRadius: 16))
                    .onChange(of: name) { _, new in
                        if new.count > 24 { name = String(new.prefix(24)) }
                    }
            }
            .card(padding: 16)

            iconCard
            colorCard

            VStack(alignment: .leading, spacing: 12) {
                CardTitle("Mesečni limit (opciono)")
                DinarField(placeholder: "npr. 15000", digits: $budget)
            }
            .card(padding: 16)

            if category != nil {
                Button("Obriši kategoriju", role: .destructive) { askDelete = true }
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
            }
        }
        .confirmationDialog("Obrisati kategoriju?", isPresented: $askDelete, titleVisibility: .visible) {
            Button("Obriši", role: .destructive, action: remove)
        } message: {
            let n = category?.expenses.count ?? 0
            Text(n > 0 ? "Obrisaće se i \(n) \(n == 1 ? "unos" : "unosa") u ovoj kategoriji." : "Kategorija će biti uklonjena.")
        }
        .sensoryFeedback(.selection, trigger: icon)
        .sensoryFeedback(.selection, trigger: color)
    }

    private var iconCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle("Ikonica")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 8), spacing: 6) {
                ForEach(Self.emojis, id: \.self) { e in
                    let selected = e == icon
                    Button {
                        icon = e
                        custom = ""
                    } label: {
                        Text(e)
                            .font(.system(size: 22))
                            .frame(maxWidth: .infinity, minHeight: 42)
                            .background(selected ? color.color.opacity(0.18) : .white.opacity(0.04),
                                        in: .rect(cornerRadius: 12))
                            .overlay {
                                if selected {
                                    RoundedRectangle(cornerRadius: 12).strokeBorder(color.color, lineWidth: 1.5)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Ikonica \(e)")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            HStack(spacing: 10) {
                Text("…ili ukucaj svoj emoji:")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.ink3)
                TextField("😊", text: $custom)
                    .font(.title3)
                    .multilineTextAlignment(.center)
                    .frame(width: 64, height: 40)
                    .background(.white.opacity(0.05), in: .rect(cornerRadius: 12))
                    .overlay {
                        if !custom.isEmpty {
                            RoundedRectangle(cornerRadius: 12).strokeBorder(color.color, lineWidth: 1.5)
                        }
                    }
                    .accessibilityLabel("Svoj emoji")
                    .onChange(of: custom) { old, new in
                        let v = String(new.prefix(12))
                        if v != new { custom = v; return }
                        // only typing changes the icon; picking from the grid clears this field
                        let t = v.trimmingCharacters(in: .whitespaces)
                        if !t.isEmpty { icon = t } else if !old.isEmpty && !Self.emojis.contains(icon) { icon = "tag" }
                    }
            }
        }
        .card(padding: 16)
    }

    private var colorCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle("Boja")
            HStack(spacing: 0) {
                ForEach(ColorSlot.allCases, id: \.self) { slot in
                    Button { color = slot } label: {
                        Circle()
                            .fill(slot.color)
                            .frame(width: 28, height: 28)
                            .padding(4)
                            .overlay {
                                if color == slot { Circle().strokeBorder(slot.color, lineWidth: 2) }
                            }
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Boja \(slot.rawValue)")
                    .accessibilityAddTraits(color == slot ? .isSelected : [])
                }
            }
        }
        .card(padding: 16)
    }

    private func save() {
        guard !trimmedName.isEmpty else { return }
        let limit = Int(budget) ?? 0
        let finalIcon = icon.isEmpty ? "🏷️" : icon
        if let category {
            category.name = trimmedName
            category.icon = finalIcon
            category.color = color
            category.budget = limit > 0 ? limit : nil
            onDone("Kategorija sačuvana")
        } else {
            let order = (categories.map(\.order).max() ?? -1) + 1
            context.insert(Category(name: trimmedName, icon: finalIcon, color: color,
                                    budget: limit > 0 ? limit : nil, order: order))
            onDone("Kategorija dodata")
        }
        try? context.save()
    }

    private func remove() {
        guard let category else { return }
        context.delete(category) // its expenses go with it (cascade)
        try? context.save()
        onDone("Kategorija obrisana")
        dismiss()
    }
}
