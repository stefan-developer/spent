import SwiftUI

/// The frame every editor sheet shares: inline title, × to close, ✓ to save, cards below.
struct EditorSheet<Content: View>: View {
    let title: String
    var canSave = true
    /// The light behind the cards.
    var glow: Color = .brand
    let onSave: () -> Void
    @ViewBuilder var content: Content

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) { content }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .background { Backdrop(color: glow).animation(.smooth, value: glow) }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) {
                        onSave()
                        dismiss()
                    }
                    .disabled(!canSave)
                }
            }
        }
    }
}

/// Whole dinars on the number pad, with "din" after them.
struct DinarField: View {
    let placeholder: String
    @Binding var digits: String
    var large = false

    var body: some View {
        HStack {
            TextField(placeholder, text: $digits)
                .keyboardType(.numberPad)
                .font(large ? .title3.weight(.semibold) : .subheadline)
                .monospacedDigit()
                .onChange(of: digits) { _, new in
                    let clean = String(new.filter { $0.isASCII && $0.isNumber }.prefix(9))
                    if clean != new { digits = clean }
                }
            Text("din").font(.subheadline).foregroundStyle(.ink3)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.white.opacity(0.05), in: .rect(cornerRadius: 16))
    }
}

/// A card's small grey heading.
struct CardTitle: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.subheadline.weight(.medium)).foregroundStyle(.ink2)
    }
}

// MARK: - Monthly budget

/// The overall monthly limit; its progress shows on Pregled.
struct BudgetEditor: View {
    var onDone: (String) -> Void

    @Environment(SettingsStore.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @State private var digits: String
    @FocusState private var focused: Bool

    init(budget: Int?, onDone: @escaping (String) -> Void) {
        self.onDone = onDone
        _digits = State(initialValue: budget.map(String.init) ?? "")
    }

    var body: some View {
        EditorSheet(title: "Mesečni budžet", onSave: save) {
            Text("Ukupan limit za mesec, bez troškova koje označiš kao „Van budžeta”. Napredak se prikazuje na Pregledu.")
                .font(.subheadline)
                .foregroundStyle(.ink2)
                .padding(.horizontal, 4)
            DinarField(placeholder: "npr. 60000", digits: $digits, large: true)
                .focused($focused)
                .card(padding: 16)
            if settings.value.monthlyBudget != nil {
                Button("Ukloni budžet", role: .destructive) {
                    settings.update { $0.monthlyBudget = nil }
                    onDone("Budžet uklonjen")
                    dismiss()
                }
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.top, 8)
            }
        }
        .task {
            try? await Task.sleep(for: .milliseconds(350))
            focused = true
        }
    }

    private func save() {
        let n = Int(digits) ?? 0
        settings.update { $0.monthlyBudget = n > 0 ? n : nil }
        onDone(n > 0 ? "Budžet sačuvan" : "Budžet uklonjen")
    }
}

// MARK: - Salary to salary

/// Payday setup (src/components/SalaryEditor.tsx): just the day. The rest is picked in advance
/// and can be changed: a weekend payday comes on Friday, and which month's salary it is.
struct SalaryEditor: View {
    var onDone: (String) -> Void

    @Environment(SettingsStore.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @State private var day: Int?
    @State private var forPrev: Bool
    @State private var nameTouched: Bool
    @State private var beforeWeekend: Bool

    init(salary: Salary?, onDone: @escaping (String) -> Void) {
        self.onDone = onDone
        _day = State(initialValue: salary?.day)
        _forPrev = State(initialValue: salary?.forPrevMonth ?? true)
        _nameTouched = State(initialValue: salary != nil)
        _beforeWeekend = State(initialValue: salary?.beforeWeekend ?? true)
    }

    /// What Save would store.
    private var draft: Salary? {
        day.map { Salary(day: $0, forPrevMonth: forPrev, beforeWeekend: beforeWeekend) }
    }

    var body: some View {
        EditorSheet(title: "Od plate do plate", canSave: day != nil, onSave: save) {
            Text("Mesec počinje danom plate umesto 1. Unosi ostaju isti, menja se samo kako se grupišu — a na Pregledu prebacuješ između meseca i plate.")
                .font(.subheadline)
                .foregroundStyle(.ink2)
                .padding(.horizontal, 4)

            VStack(alignment: .leading, spacing: 12) {
                CardTitle("Plata stiže")
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                    ForEach(1...31, id: \.self) { d in
                        let selected = d == day
                        Button { pick(d) } label: {
                            Text("\(d)")
                                .font(.subheadline.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(selected ? .onBrand : .ink2)
                                .frame(maxWidth: .infinity, minHeight: 40)
                                .background(selected ? Color.brand : .white.opacity(0.05),
                                            in: .rect(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(d). u mesecu")
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                if let day, day > 28 {
                    Text("U kraćim mesecima računa se poslednji dan.")
                        .font(.caption)
                        .foregroundStyle(.ink3)
                }
                if let draft {
                    Divider().overlay(.white.opacity(0.07)).padding(.vertical, 2)
                    Toggle(isOn: $beforeWeekend) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Ako padne vikendom, stiže u petak").font(.subheadline)
                            Text(nextPayday(draft)).font(.caption).foregroundStyle(.ink3)
                        }
                    }
                    .tint(.brand)
                }
            }
            .card(padding: 16)
            .sensoryFeedback(.selection, trigger: day)

            if let draft {
                preview(draft)
            }

            if settings.value.salary != nil {
                Button("Isključi — samo kalendarski meseci", role: .destructive) {
                    settings.update {
                        $0.salary = nil
                        $0.view = nil
                    }
                    onDone("Vraćeno na kalendarske mesece")
                    dismiss()
                }
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.top, 8)
            }
        }
    }

    /// "Sledeća: petak, 25. dec, jer je 27. nedelja"
    private func nextPayday(_ salary: Salary) -> String {
        var cfg = salary.cfg
        let next = cfg.current.adding(1)
        let day = cfg.range(next).start
        cfg.beforeWeekend = false
        let usual = cfg.range(next).start
        return "Sledeća: \(Fmt.weekday(day)), \(Fmt.shortDate(day))"
            + (day == usual ? "" : ", jer je \(YMD.parts(usual).day). \(Fmt.weekday(usual))")
    }

    /// The period running now under this payday, and which month's salary it is.
    private func preview(_ salary: Salary) -> some View {
        let cfg = salary.cfg
        let current = cfg.current
        // the naming question uses this month: "Plata koja stigne 10. decembra je"
        let today = YMD.parts(YMD.today())
        let thisMonth = Month(year: today.year, month: today.month - 1)
        let payday = YMD.parts(cfg.range(thisMonth.adding(-cfg.lag)).start)
        return VStack(alignment: .leading, spacing: 0) {
            Text("Sada traje").font(.caption.weight(.medium)).foregroundStyle(.ink3)
            Text(PeriodCfg.salaryName(current))
                .font(.title3.weight(.semibold))
                .padding(.top, 4)
                .contentTransition(.numericText())
            Text(cfg.range(current).label)
                .font(.subheadline)
                .foregroundStyle(.ink2)
                .padding(.top, 2)
            Divider().overlay(.white.opacity(0.07)).padding(.vertical, 14)
            Text("Plata koja stigne \(payday.day). \(Fmt.monthsGen[payday.month - 1]) je:")
                .font(.caption)
                .foregroundStyle(.ink3)
            Picker("Naziv plate", selection: Binding(get: { forPrev }, set: { forPrev = $0; nameTouched = true })) {
                Text(PeriodCfg.salaryAdj(thisMonth.adding(-1).month).lowercased()).tag(true)
                Text(PeriodCfg.salaryAdj(thisMonth.month).lowercased()).tag(false)
            }
            .pickerStyle(.segmented)
            .fixedSize()
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 16)
        .animation(.snappy, value: forPrev)
    }

    private func pick(_ d: Int) {
        day = d
        // early paydays usually pay out the previous month, late ones the month itself
        if !nameTouched { forPrev = d <= 15 }
    }

    private func save() {
        guard let draft else { return }
        let first = settings.value.salary == nil
        settings.update {
            $0.salary = draft
            if first { $0.view = .salary }
        }
        onDone(first ? "Plata podešena" : "Sačuvano")
    }
}
