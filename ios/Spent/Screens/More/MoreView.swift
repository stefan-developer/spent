import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Još (src/screens/More.tsx): categories, the monthly budget and payday, what repeats every
/// month, and the data.
struct MoreView: View {
    var showToast: (String) -> Void

    @Environment(\.modelContext) private var context
    @Environment(SettingsStore.self) private var settings
    @Query(sort: \Category.order) private var categories: [Category]
    @Query private var expenses: [Expense]
    @Query(sort: \Recurring.next) private var recurring: [Recurring]

    @State private var editor: Editor?
    @State private var exportFile: ExportFile?
    @State private var showExporter = false
    @State private var showImporter = false
    @State private var pendingImport: Data?

    /// Which editor sheet is open.
    private enum Editor: Identifiable {
        case category(Category?)
        case budget
        case salary
        case recurring(Recurring)

        var id: String {
            switch self {
            case .category(let c): c.map { "category-\($0.persistentModelID.hashValue)" } ?? "category-new"
            case .budget: "budget"
            case .salary: "salary"
            case .recurring(let r): "recurring-\(r.persistentModelID.hashValue)"
            }
        }
    }

    var body: some View {
        NavigationStack {
            List {
                categoriesSection
                budgetSection
                if !recurring.isEmpty { recurringSection }
                dataSection
                aboutSection
            }
            .scrollContentBackground(.hidden)
            .background { Backdrop() }
            .navigationTitle("Još")
            .navigationSubtitle("Kategorije, budžet i podaci")
            .contentMargins(.bottom, .tabBottom, for: .scrollContent)
        }
        .sheet(item: $editor) { editor in
            switch editor {
            case .category(let c): CategoryEditor(category: c, onDone: showToast)
            case .budget: BudgetEditor(budget: settings.value.monthlyBudget, onDone: showToast)
            case .salary: SalaryEditor(salary: settings.value.salary, onDone: showToast)
            case .recurring(let r):
                EntryView(request: EntryRequest(recurring: r, defaultDate: r.next), onDone: showToast)
            }
        }
        .fileExporter(isPresented: $showExporter, document: exportFile, contentType: exportFile?.type ?? .json,
                      defaultFilename: exportFile?.filename) { result in
            if case .success = result, let message = exportFile?.message { showToast(message) }
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json, .plainText]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            if let data = try? Data(contentsOf: url) {
                pendingImport = data
            } else {
                showToast("Fajl ne može da se pročita")
            }
        }
        .alert("Uvesti backup?", isPresented: Binding(
            get: { pendingImport != nil },
            set: { if !$0 { pendingImport = nil } })
        ) {
            Button("Uvezi", role: .destructive, action: runImport)
            Button("Otkaži", role: .cancel) { pendingImport = nil }
        } message: {
            Text("Svi postojeći podaci biće zamenjeni sadržajem fajla.")
        }
    }

    // MARK: Sections

    private var categoriesSection: some View {
        Section("Kategorije") {
            ForEach(categories) { c in
                Button { editor = .category(c) } label: {
                    HStack(spacing: 12) {
                        CategoryTile(icon: c.icon, color: c.color, size: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(c.name)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            if let budget = c.budget, budget > 0 {
                                Text("Limit \(Fmt.din(budget))").font(.caption).foregroundStyle(.ink3)
                            }
                        }
                        Spacer(minLength: 8)
                        Image(systemName: "pencil")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.ink3)
                    }
                }
                .listRowBackground(Color.surface)
            }
            Button { editor = .category(nil) } label: {
                Label("Nova kategorija", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.brand)
                    .frame(maxWidth: .infinity)
            }
            .listRowBackground(Color.surface)
        }
    }

    private var budgetSection: some View {
        Section("Budžet") {
            Button { editor = .budget } label: {
                MoreRow(title: "Mesečni budžet",
                        subtitle: settings.value.monthlyBudget.map { Fmt.din($0) } ?? "Nije podešen",
                        systemImage: "wallet.bifold.fill", tint: .brand, chevron: true)
            }
            .listRowBackground(Color.surface)
            Button { editor = .salary } label: {
                MoreRow(title: "Od plate do plate",
                        subtitle: settings.value.salary.map {
                            "\($0.day). u mesecu · sledeća \(Fmt.shortDate($0.cfg.range($0.cfg.current.adding(1)).start))"
                        } ?? "Nije podešeno",
                        systemImage: "banknote.fill", tint: ColorSlot.yellow.color, chevron: true)
            }
            .listRowBackground(Color.surface)
        }
    }

    private var recurringSection: some View {
        Section {
            ForEach(recurring) { r in
                Button { editor = .recurring(r) } label: {
                    HStack(spacing: 12) {
                        CategoryTile(icon: r.category?.icon ?? "📦", color: r.category?.color ?? .gray, size: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.note ?? r.category?.name ?? "")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text("\(r.onPayday ? "Uz platu" : "Sledeći") \(Fmt.shortDate(r.next))\(r.outsideBudget ? " · van budžeta" : "")")
                                .font(.caption)
                                .foregroundStyle(.ink3)
                        }
                        Spacer(minLength: 8)
                        Text(Fmt.din(r.amount))
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                    }
                }
                .listRowBackground(Color.surface)
            }
        } header: {
            Text("Redovni troškovi")
        } footer: {
            Text("Ukupno \(Fmt.din(recurring.reduce(0) { $0 + $1.amount })) mesečno. Upisuju se sami kad otvoriš aplikaciju. Novi dodaješ uz trošak, dugmetom „Svakog meseca”.")
        }
    }

    private var dataSection: some View {
        Section {
            Button(action: exportBackup) {
                MoreRow(title: "Sačuvaj backup (JSON)", subtitle: "Kompletna kopija svih podataka",
                        systemImage: "square.and.arrow.down.fill", tint: .brand)
            }
            .listRowBackground(Color.surface)
            Button(action: exportCSV) {
                MoreRow(title: "Izvezi CSV", subtitle: "Za Excel ili Google Sheets",
                        systemImage: "tablecells.fill", tint: ColorSlot.aqua.color)
            }
            .listRowBackground(Color.surface)
            Button { showImporter = true } label: {
                MoreRow(title: "Uvezi backup", subtitle: "Zamenjuje postojeće podatke",
                        systemImage: "square.and.arrow.up.fill", tint: ColorSlot.blue.color)
            }
            .listRowBackground(Color.surface)
        } header: {
            Text("Podaci")
        } footer: {
            Text("\(Fmt.num(expenses.count)) unosa · \(categories.count) kategorija. Backup iz web aplikacije (Još → Sačuvaj backup) uvozi se ovde.")
        }
    }

    private var aboutSection: some View {
        Section {
            HStack(alignment: .top, spacing: 12) {
                MoreIcon(systemImage: "checkmark.shield.fill", tint: .brand)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Spent v0.1").font(.subheadline.weight(.medium))
                    Text("Svi podaci ostaju u tvom telefonu — nema servera, naloga ni praćenja. Povremeno sačuvaj backup za svaki slučaj.")
                        .font(.caption)
                        .foregroundStyle(.ink2)
                }
            }
            .padding(.vertical, 4)
            .listRowBackground(Color.surface)
        }
    }

    // MARK: Data

    private func exportBackup() {
        do {
            exportFile = ExportFile(data: try Backup.export(context, settings: settings.value), type: .json,
                                    filename: Backup.exportFilename, message: "Backup sačuvan")
            showExporter = true
        } catch {
            showToast("Backup nije uspeo")
        }
    }

    private func exportCSV() {
        do {
            exportFile = ExportFile(data: try Backup.csv(context), type: .commaSeparatedText,
                                    filename: Backup.csvFilename, message: "CSV sačuvan")
            showExporter = true
        } catch {
            showToast("Izvoz nije uspeo")
        }
    }

    private func runImport() {
        guard let data = pendingImport else { return }
        pendingImport = nil
        do {
            let result = try Backup.importData(data, into: context, settings: settings)
            showToast("Uvezeno: \(result.expenses) troškova")
        } catch {
            showToast(error.localizedDescription)
        }
    }
}

private struct MoreIcon: View {
    let systemImage: String
    let tint: Color

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: 36, height: 36)
            .background(tint.opacity(0.16), in: .rect(cornerRadius: 10))
    }
}

private struct MoreRow: View {
    let title: String
    let subtitle: String
    let systemImage: String
    let tint: Color
    var chevron = false

    var body: some View {
        HStack(spacing: 12) {
            MoreIcon(systemImage: systemImage, tint: tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.medium)).foregroundStyle(.white)
                Text(subtitle).font(.caption).foregroundStyle(.ink3)
            }
            if chevron {
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.ink3)
            }
        }
    }
}

/// A backup or CSV as a file for the system's "save to Files" sheet.
nonisolated struct ExportFile: FileDocument {
    static let readableContentTypes: [UTType] = [.json, .commaSeparatedText]

    var data: Data
    var type: UTType = .json
    var filename = ""
    /// The toast once it's saved.
    var message = ""

    init(data: Data, type: UTType, filename: String, message: String) {
        self.data = data
        self.type = type
        self.filename = filename
        self.message = message
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
