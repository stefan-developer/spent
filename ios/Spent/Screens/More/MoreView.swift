import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Još. For now only the backup, so real data can come over from the web app;
/// categories, budget and payday arrive in phase 3.
struct MoreView: View {
    var showToast: (String) -> Void

    @Environment(\.modelContext) private var context
    @Environment(SettingsStore.self) private var settings
    @Query private var categories: [Category]
    @Query private var expenses: [Expense]

    @State private var exportDocument: BackupDocument?
    @State private var showExporter = false
    @State private var showImporter = false
    @State private var pendingImport: Data?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button(action: export) {
                        MoreRow(title: "Sačuvaj backup (JSON)", subtitle: "Kompletna kopija svih podataka",
                                systemImage: "square.and.arrow.down.fill", tint: .lime)
                    }
                    Button { showImporter = true } label: {
                        MoreRow(title: "Uvezi backup", subtitle: "Zamenjuje postojeće podatke",
                                systemImage: "square.and.arrow.up.fill", tint: ColorSlot.blue.color)
                    }
                } header: {
                    Text("Podaci")
                } footer: {
                    Text("\(expenses.count) troškova · \(categories.count) kategorija. Backup iz web aplikacije (Još → Sačuvaj backup) uvozi se ovde.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(.black)
            .navigationTitle("Još")
        }
        .fileExporter(isPresented: $showExporter, document: exportDocument, contentType: .json,
                      defaultFilename: Backup.exportFilename) { result in
            if case .success = result { showToast("Backup sačuvan") }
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

    private func export() {
        do {
            exportDocument = BackupDocument(data: try Backup.export(context, settings: settings.value))
            showExporter = true
        } catch {
            showToast("Backup nije uspeo")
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

private struct MoreRow: View {
    let title: String
    let subtitle: String
    let systemImage: String
    let tint: Color

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 36, height: 36)
                .background(tint.opacity(0.16), in: .rect(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.medium)).foregroundStyle(.white)
                Text(subtitle).font(.caption).foregroundStyle(.ink3)
            }
        }
    }
}

/// The backup as a file for the system's "save to Files" sheet.
nonisolated struct BackupDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json]

    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
