import SwiftData
import SwiftUI

/// New expense or editing one (src/components/EntryPage.tsx): amount on the number pad, date
/// (today, yesterday or any day, ahead included), category grid, per-category tag suggestions,
/// note; deleting when editing. Saving waits above the keyboard, always in reach.
struct EntryView: View {
    let request: EntryRequest
    var onDone: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(SettingsStore.self) private var settings
    @Query(sort: \Category.order) private var categories: [Category]
    @Query private var expenses: [Expense]

    @State private var digits: String
    @State private var category: Category?
    @State private var date: String
    @State private var tag: String
    @State private var note: String
    @State private var showCalendar = false
    @State private var askDelete = false
    @FocusState private var focus: Field?

    private enum Field { case amount, tag, note }

    init(request: EntryRequest, onDone: @escaping (String) -> Void) {
        self.request = request
        self.onDone = onDone
        let e = request.editing
        _digits = State(initialValue: e.map { String($0.amount) } ?? "")
        _category = State(initialValue: e?.category ?? request.defaultCategory)
        _date = State(initialValue: e?.date ?? request.defaultDate)
        _tag = State(initialValue: e?.tag ?? "")
        _note = State(initialValue: e?.note ?? "")
    }

    private var isEditing: Bool { request.editing != nil }
    private var amount: Int { Int(digits) ?? 0 }
    private var selectedCategory: Category? {
        guard let category, categories.contains(where: { $0 === category }) else { return nil }
        return category
    }
    private var isValid: Bool { amount > 0 && selectedCategory != nil }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    amountHero
                    dateChips
                    categoryCard
                    tagCard
                    noteCard
                    if isEditing {
                        Button("Obriši trošak", role: .destructive) { askDelete = true }
                            .font(.subheadline.weight(.semibold))
                            .padding(.top, 4)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.immediately) // the number pad has no key of its own for that
            .scrollEdgeEffectStyle(.hard, for: .bottom)
            .safeAreaBar(edge: .bottom) {
                saveButton
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
            }
            .background {
                // the light takes the chosen category's color
                Backdrop(color: selectedCategory?.color.color ?? .brand)
                    .animation(.smooth, value: selectedCategory?.color)
            }
            .navigationTitle(isEditing ? "Izmena troška" : "Novi trošak")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
            .confirmationDialog("Obrisati trošak?", isPresented: $askDelete, titleVisibility: .visible) {
                Button("Obriši", role: .destructive, action: remove)
            } message: {
                Text("\(Fmt.din(request.editing?.amount ?? 0)) — ovo se ne može poništiti.")
            }
        }
        .sensoryFeedback(.selection, trigger: category?.persistentModelID)
        .task {
            guard !isEditing else { return }
            if category == nil { category = lastUsedCategory }
            // after the sheet slides in, so the number pad comes up right away
            try? await Task.sleep(for: .milliseconds(350))
            focus = .amount
        }
    }

    // MARK: Sections

    /// The amount, big on the screen's own light. The field behind it only takes the digits; the
    /// text shows them with thousands dots as you type.
    private var amountHero: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(Fmt.num(amount))
                .font(.system(size: 58, weight: .bold, design: .rounded))
                .foregroundStyle(amount > 0 ? .white : .ink3)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText(value: Double(amount)))
                .animation(.snappy(duration: 0.2), value: amount)
                .accessibilityHidden(true)
                .background {
                    TextField("", text: $digits)
                        .keyboardType(.numberPad)
                        .focused($focus, equals: .amount)
                        .foregroundStyle(.clear)
                        .tint(.clear)
                        .allowsHitTesting(false) // a tap on it could put its unseen cursor mid-number
                        .accessibilityLabel("Iznos u dinarima")
                        .onChange(of: digits) { _, new in
                            let clean = String(new.filter { $0.isASCII && $0.isNumber }.prefix(9))
                            if clean != new { digits = clean }
                        }
                }
            Text("din")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.ink2)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
        .onTapGesture { focus = .amount }
    }

    private var dateChips: some View {
        let today = YMD.today()
        let yesterday = YMD.addDays(today, -1)
        let custom = date != today && date != yesterday
        return VStack(spacing: 12) {
            HStack(spacing: 8) {
                Chip(title: "Danas", selected: date == today, compact: true) {
                    date = today
                    showCalendar = false
                }
                Chip(title: "Juče", selected: date == yesterday, compact: true) {
                    date = yesterday
                    showCalendar = false
                }
                Chip(title: custom ? Fmt.fullDate(date) : "Datum", systemImage: "calendar",
                     selected: custom, compact: true) {
                    showCalendar.toggle()
                    if showCalendar { focus = nil } // the keyboard would cover half of it
                }
            }
            if showCalendar {
                DatePicker("Izaberi datum", selection: dateBinding, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .tint(.brand)
                    .card(padding: 16)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.bottom, 4)
        .animation(.snappy, value: showCalendar)
    }

    private var categoryCard: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
            ForEach(categories) { c in
                let selected = c === selectedCategory
                Button { category = c } label: {
                    VStack(spacing: 4) {
                        CategoryIcon(icon: c.icon, color: c.color.color, size: 26)
                            .frame(height: 30)
                        Text(c.name)
                            .font(.system(size: 10, weight: .medium))
                            .lineLimit(1)
                            .foregroundStyle(selected ? .white : .ink2)
                    }
                    .padding(.horizontal, 3)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity)
                    .background(selected ? c.color.color.opacity(0.32) : .clear, in: .rect(cornerRadius: 16))
                    .overlay {
                        if selected {
                            RoundedRectangle(cornerRadius: 16).strokeBorder(c.color.color, lineWidth: 1.5)
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .card(padding: 10)
    }

    private var tagCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("Oznaka")
            if !tagSuggestions.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(tagSuggestions, id: \.self) { t in
                            let active = tag.trimmingCharacters(in: .whitespaces).lowercased() == t.lowercased()
                            Chip(title: "#\(t)", selected: active, compact: true) {
                                tag = active ? "" : t
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .scrollIndicators(.hidden)
                .padding(.horizontal, -16)
            }
            inputField("npr. gorivo, servis… (opciono)", text: $tag, field: .tag, limit: 24)
        }
        .card(padding: 16)
    }

    private var noteCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("Beleška")
            inputField("npr. Maxi, kafa, gorivo... (opciono)", text: $note, field: .note, limit: 80)
        }
        .card(padding: 16)
    }

    private var saveButton: some View {
        Button(action: save) {
            Text(isEditing ? "Sačuvaj izmenu" : amount > 0 ? "Sačuvaj \(Fmt.din(amount))" : "Sačuvaj")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(isValid ? .onBrand : .ink3)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
        }
        .buttonStyle(.glassProminent)
        .tint(.brand)
        .disabled(!isValid)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.ink2)
    }

    private func inputField(_ placeholder: String, text: Binding<String>, field: Field, limit: Int) -> some View {
        TextField(placeholder, text: text)
            .focused($focus, equals: field)
            .submitLabel(.done)
            .font(.subheadline)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(.white.opacity(0.05), in: .rect(cornerRadius: 16))
            .onChange(of: text.wrappedValue) { _, new in
                if new.count > limit { text.wrappedValue = String(new.prefix(limit)) }
            }
    }

    // MARK: Data

    private var dateBinding: Binding<Date> {
        Binding(get: { YMD.date(date) }, set: { date = YMD.from($0) })
    }

    /// The category of the most recently added expense: the web remembers the last one saved.
    private var lastUsedCategory: Category? {
        expenses.max { $0.createdAt < $1.createdAt }?.category
    }

    /// Tags already used with the selected category, most used first (max 8). Anything else
    /// goes in the free-text field.
    private var tagSuggestions: [String] {
        guard let selected = selectedCategory else { return [] }
        var stats: [String: (display: String, count: Int)] = [:]
        var order: [String] = []
        for e in expenses where e.category === selected {
            guard let t = e.tag else { continue }
            let key = t.lowercased()
            if let s = stats[key] {
                stats[key] = (s.display, s.count + 1)
            } else {
                stats[key] = (t, 1)
                order.append(key)
            }
        }
        return order
            .enumerated()
            .sorted { a, b in
                let ca = stats[a.element]!.count, cb = stats[b.element]!.count
                return ca != cb ? ca > cb : a.offset < b.offset
            }
            .prefix(8)
            .map { stats[$0.element]!.display }
    }

    private func save() {
        guard isValid, let category = selectedCategory else { return }
        let cleanTag = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        // name the period when the entry lands outside the one it was opened from
        let cfg = settings.periodCfg
        let target = cfg.period(of: date)
        func elsewhere(_ from: String) -> Bool { cfg.period(of: from) != target }

        let message: String
        if let e = request.editing {
            message = elsewhere(e.date) ? "Premešteno u \(cfg.accusative(target))" : "Izmena sačuvana"
            e.amount = amount
            e.category = category
            e.date = date
            e.tag = cleanTag.isEmpty ? nil : cleanTag
            e.note = cleanNote.isEmpty ? nil : cleanNote
        } else {
            message = elsewhere(request.defaultDate) ? "Sačuvano za \(cfg.accusative(target))" : "Sačuvano"
            context.insert(Expense(amount: amount, category: category, date: date,
                                   tag: cleanTag.isEmpty ? nil : cleanTag,
                                   note: cleanNote.isEmpty ? nil : cleanNote))
        }
        try? context.save()
        onDone(message)
        dismiss()
    }

    private func remove() {
        guard let e = request.editing else { return }
        context.delete(e)
        try? context.save()
        onDone("Obrisano")
        dismiss()
    }
}
