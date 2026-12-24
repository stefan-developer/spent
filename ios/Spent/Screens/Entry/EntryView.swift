import SwiftData
import SwiftUI

/// New expense or editing one (src/components/EntryPage.tsx): amount on the number pad, date
/// (today, yesterday or any day, ahead included), category grid, per-category tag suggestions,
/// note; deleting when editing. Saving waits above the keyboard, always in reach.
///
/// It also edits what repeats every month (`request.recurring`): the same fields, with the day of
/// the next one in place of the date.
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
    @State private var repeats: Bool
    @State private var outsideBudget: Bool
    @State private var showCalendar = false
    @State private var askDelete = false
    @FocusState private var focus: Field?

    private enum Field { case amount, tag, note }

    init(request: EntryRequest, onDone: @escaping (String) -> Void) {
        self.request = request
        self.onDone = onDone
        let e = request.editing, r = request.recurring
        _digits = State(initialValue: (e?.amount ?? r?.amount).map(String.init) ?? "")
        _category = State(initialValue: e?.category ?? r?.category ?? request.defaultCategory)
        _date = State(initialValue: e?.date ?? request.defaultDate)
        _tag = State(initialValue: e?.tag ?? r?.tag ?? "")
        _note = State(initialValue: e?.note ?? r?.note ?? "")
        _repeats = State(initialValue: e?.recurring != nil)
        _outsideBudget = State(initialValue: e?.outsideBudget ?? r?.outsideBudget ?? false)
    }

    private var isNew: Bool { request.editing == nil && request.recurring == nil }
    /// Offered on the latest of a monthly expense, whose changes carry on to the next ones; the
    /// ones before it are history.
    private var canRepeat: Bool {
        guard request.recurring == nil else { return false }
        guard let e = request.editing, let r = e.recurring else { return true }
        return !r.expenses.contains { $0.date > e.date }
    }
    /// When this one comes again. Correcting an entry's date doesn't move the ones after it.
    private var next: (date: String, onPayday: Bool) {
        if let r = request.editing?.recurring { return (r.next, r.onPayday) }
        return (Recurring.next(after: max(date, YMD.today()), day: YMD.parts(date).day, onPayday: isPayday,
                               salary: settings.value.salary), isPayday)
    }
    /// The chosen date is one the salary comes on: then what repeats comes with it.
    private var isPayday: Bool {
        guard let cfg = settings.value.salary?.cfg else { return false }
        return cfg.range(cfg.period(of: date)).start == date
    }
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
                    if request.recurring == nil { dateChips } else { nextDate }
                    extraChips
                    categoryCard
                    tagCard
                    noteCard
                    if !isNew {
                        Button(request.recurring == nil ? "Obriši trošak" : "Ukini redovni trošak",
                               role: .destructive) { askDelete = true }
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
            .navigationTitle(isNew ? "Novi trošak" : request.recurring == nil ? "Izmena troška" : "Redovni trošak")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
            .confirmationDialog(request.recurring == nil ? "Obrisati trošak?" : "Ukinuti redovni trošak?",
                                isPresented: $askDelete, titleVisibility: .visible) {
                if let r = request.recurring {
                    Button("Ukini", role: .destructive) { remove(r, message: "Redovni trošak ukinut") }
                } else if let e = request.editing {
                    if let r = e.recurring {
                        Button("Obriši samo ovaj", role: .destructive) { remove(e) }
                        Button("Obriši i ne ponavljaj više", role: .destructive) {
                            context.delete(r)
                            remove(e)
                        }
                    } else {
                        Button("Obriši", role: .destructive) { remove(e) }
                    }
                }
            } message: {
                Text(request.recurring == nil ? "\(Fmt.din(request.editing?.amount ?? 0)) — ovo se ne može poništiti."
                    : "Više se neće upisivati. Dosadašnji unosi ostaju.")
            }
        }
        .sensoryFeedback(.selection, trigger: category?.persistentModelID)
        .task {
            guard isNew else { return }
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
                calendar(DatePicker("Izaberi datum", selection: dateBinding, displayedComponents: .date))
            }
        }
        .animation(.snappy, value: showCalendar)
    }

    /// In place of the date for what repeats: the day of the next one, and so of all after it.
    private var nextDate: some View {
        VStack(spacing: 12) {
            Chip(title: "Sledeći \(Fmt.fullDate(date))", systemImage: "calendar", selected: showCalendar, compact: true) {
                showCalendar.toggle()
                if showCalendar { focus = nil }
            }
            if showCalendar {
                calendar(DatePicker("Izaberi datum", selection: dateBinding,
                                    in: YMD.date(YMD.addDays(YMD.today(), 1))..., displayedComponents: .date))
            }
        }
        .animation(.snappy, value: showCalendar)
    }

    private func calendar(_ picker: some View) -> some View {
        picker
            .datePickerStyle(.graphical)
            .tint(.brand)
            .card(padding: 16)
            .transition(.opacity.combined(with: .move(edge: .top)))
    }

    /// Both off for an ordinary expense; a line says what a chosen one does.
    private var extraChips: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                if canRepeat {
                    Chip(title: "Svakog meseca", systemImage: "repeat", selected: repeats, compact: true) { repeats.toggle() }
                }
                Chip(title: "Van budžeta", systemImage: "circle.dashed", selected: outsideBudget, compact: true) {
                    outsideBudget.toggle()
                }
            }
            if canRepeat && repeats {
                hint("Upisuje se sam\(next.onPayday ? " na dan plate" : ""), sledeći put \(Fmt.shortDate(next.date))")
            } else if request.recurring != nil && isPayday {
                hint("Upisuje se na dan plate")
            }
            if outsideBudget {
                hint("Ne puni prsten, ali se vidi u ukupnom iznosu")
            }
        }
        .padding(.bottom, 4)
        .animation(.snappy, value: repeats)
        .animation(.snappy, value: outsideBudget)
        .sensoryFeedback(.selection, trigger: repeats)
        .sensoryFeedback(.selection, trigger: outsideBudget)
    }

    private func hint(_ text: String) -> some View {
        Text(text).font(.caption).foregroundStyle(.ink2).transition(.opacity)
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
            Text(!isNew ? "Sačuvaj izmenu" : amount > 0 ? "Sačuvaj \(Fmt.din(amount))" : "Sačuvaj")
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
    /// Ones that enter themselves don't count.
    private var lastUsedCategory: Category? {
        expenses.filter { $0.recurring == nil }.max { $0.createdAt < $1.createdAt }?.category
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
        func clean(_ s: String) -> String? {
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? nil : t
        }
        let tag = clean(tag), note = clean(note)

        if let r = request.recurring {
            r.amount = amount
            r.category = category
            r.tag = tag
            r.note = note
            r.outsideBudget = outsideBudget
            if date != r.next {
                r.day = YMD.parts(date).day
                r.onPayday = isPayday
                r.next = date
            }
            try? context.save()
            onDone("Redovni trošak sačuvan")
            dismiss()
            return
        }

        // name the period when the entry lands outside the one it was opened from
        let cfg = settings.periodCfg
        let target = cfg.period(of: date)
        func elsewhere(_ from: String) -> Bool { cfg.period(of: from) != target }

        var message: String
        let expense: Expense
        if let e = request.editing {
            expense = e
            if canRepeat, let r = e.recurring {
                // the ones after it take over only what changed here: the rest may be newer in Još
                if amount != e.amount { r.amount = amount }
                if category !== e.category { r.category = category }
                if tag != e.tag { r.tag = tag }
                if note != e.note { r.note = note }
                if outsideBudget != e.outsideBudget { r.outsideBudget = outsideBudget }
            }
            message = elsewhere(e.date) ? "Premešteno u \(cfg.accusative(target))" : "Izmena sačuvana"
            e.amount = amount
            e.category = category
            e.date = date
            e.tag = tag
            e.note = note
            e.outsideBudget = outsideBudget
        } else {
            message = elsewhere(request.defaultDate) ? "Sačuvano za \(cfg.accusative(target))" : "Sačuvano"
            expense = Expense(amount: amount, category: category, date: date, tag: tag, note: note,
                              outsideBudget: outsideBudget)
            context.insert(expense)
        }
        if canRepeat {
            if let r = expense.recurring {
                if !repeats { context.delete(r) } // the ones already entered stay
            } else if repeats {
                let next = next
                let r = Recurring(amount: amount, category: category, day: YMD.parts(date).day,
                                  onPayday: next.onPayday, next: next.date, tag: tag, note: note, outsideBudget: outsideBudget)
                context.insert(r)
                expense.recurring = r
                message += " · sledeći \(Fmt.shortDate(next.date))"
            }
        }
        try? context.save()
        onDone(message)
        dismiss()
    }

    private func remove(_ item: some PersistentModel, message: String = "Obrisano") {
        context.delete(item)
        try? context.save()
        onDone(message)
        dismiss()
    }
}
