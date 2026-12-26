import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct BackupView: View {
    static let lastBackupKey = "wearcost_last_backup"

    @Environment(\.modelContext) private var modelContext
    @Query private var items: [WardrobeItem]
    @Query private var outfits: [SavedOutfit]
    @AppStorage(BackupView.lastBackupKey) private var lastBackup: Double = 0

    @State private var isPreparing = false
    @State private var exportFile: ExportedFile?
    /// Separate from `exportFile`, which has to outlive the save panel: this turns false before the result arrives.
    @State private var isExporting = false
    @State private var showingImporter = false
    @State private var pendingRestore: WardrobeBackup?
    @State private var outcome: Outcome?

    private struct Outcome {
        let title: String
        let message: String
    }

    private var isEmpty: Bool { items.isEmpty && outfits.isEmpty }

    var body: some View {
        Form {
            Section {
                Button {
                    Task { await prepareBackup() }
                } label: {
                    HStack {
                        Label("Back Up Now", systemImage: "externaldrive.badge.plus")
                            .foregroundStyle(isEmpty ? Color.secondary : Color.accentColor)
                        Spacer()
                        if isPreparing { ProgressView() }
                    }
                }
                .disabled(isEmpty || isPreparing)

                LabeledContent("Last backup", value: Self.lastBackupText(lastBackup))
            } header: {
                Text("Backup")
            } footer: {
                Text("Saves every garment, photo, wear and outfit in one file. Keep it in iCloud Drive or somewhere else off this device.")
            }

            Section {
                Button {
                    showingImporter = true
                } label: {
                    Label("Restore from Backup", systemImage: "arrow.counterclockwise")
                }
                .confirmationDialog(
                    "Restore this backup?",
                    isPresented: Binding(get: { pendingRestore != nil }, set: { if !$0 { pendingRestore = nil } }),
                    titleVisibility: .visible,
                    presenting: pendingRestore
                ) { backup in
                    if isEmpty {
                        Button("Restore") { restore(backup, mode: .replace) }
                    } else {
                        Button("Add What's Missing") { restore(backup, mode: .merge) }
                        Button("Replace Everything", role: .destructive) { restore(backup, mode: .replace) }
                    }
                    Button("Cancel", role: .cancel) {}
                } message: { backup in
                    Text(restoreMessage(for: backup))
                }
            } header: {
                Text("Restore")
            } footer: {
                Text("You can add only what's missing, or make your wardrobe match the backup exactly.")
            }

            Section {
                Button {
                    export(ExportedFile(
                        data: Data(WardrobeSpreadsheet.csv(
                            for: items,
                            currencyCode: CurrencyManager.shared.selectedCurrencyCode
                        ).utf8),
                        type: .commaSeparatedText,
                        name: "WearCost \(Self.fileDate)"
                    ))
                } label: {
                    Label("Export as Spreadsheet", systemImage: "tablecells")
                        .foregroundStyle(items.isEmpty ? Color.secondary : Color.accentColor)
                }
                .disabled(items.isEmpty)
            } header: {
                Text("Spreadsheet")
            } footer: {
                Text("A CSV file with each garment's price, wears and cost per wear. It can't be used to restore.")
            }
        }
        .navigationTitle("Backup and Export")
        .navigationBarTitleDisplayMode(.inline)
        .fileExporter(
            isPresented: $isExporting,
            document: exportFile,
            contentType: exportFile?.type ?? .data,
            defaultFilename: exportFile?.name
        ) { result in
            finishExport(result)
        }
        .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.wearCostBackup]) { result in
            Task { await openBackup(result) }
        }
        .alert(
            outcome?.title ?? "",
            isPresented: Binding(get: { outcome != nil }, set: { if !$0 { outcome = nil } }),
            presenting: outcome
        ) { _ in
            Button("OK") {}
        } message: { outcome in
            Text(outcome.message)
        }
    }

    static func lastBackupText(_ timestamp: Double) -> String {
        guard timestamp > 0 else { return "Never" }
        let date = Date(timeIntervalSince1970: timestamp)
        if Calendar.current.isDateInToday(date) { return "Today" }
        return date.formatted(date: .abbreviated, time: .omitted)
    }

    private static var fileDate: String {
        Date.now.formatted(.iso8601.year().month().day().dateSeparator(.dash))
    }

    // MARK: - Backup

    private func export(_ file: ExportedFile) {
        exportFile = file
        isExporting = true
    }

    private func prepareBackup() async {
        isPreparing = true
        defer { isPreparing = false }

        do {
            let backup = try WardrobeBackup(from: modelContext)
            let data = try await Task.detached(priority: .userInitiated) { try backup.encoded() }.value
            export(ExportedFile(data: data, type: .wearCostBackup, name: "WearCost Backup \(Self.fileDate)"))
        } catch {
            outcome = Outcome(title: "Couldn't make the backup", message: error.localizedDescription)
        }
    }

    private func finishExport(_ result: Result<URL, Error>) {
        let isBackup = exportFile?.type == .wearCostBackup
        exportFile = nil
        switch result {
        case .success:
            if isBackup { lastBackup = Date.now.timeIntervalSince1970 }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .failure(let error):
            outcome = Outcome(title: "Couldn't save the file", message: error.localizedDescription)
        }
    }

    // MARK: - Restore

    private func openBackup(_ result: Result<URL, Error>) async {
        do {
            let url = try result.get()
            pendingRestore = try await Task.detached(priority: .userInitiated) {
                let hasAccess = url.startAccessingSecurityScopedResource()
                defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }
                return try WardrobeBackup(fileData: Data(contentsOf: url))
            }.value
        } catch {
            outcome = Outcome(title: "Couldn't open the backup", message: error.localizedDescription)
        }
    }

    private func restoreMessage(for backup: WardrobeBackup) -> String {
        let contents = [
            backup.garments.count.counted("garment"),
            backup.wearCount.counted("wear"),
            backup.outfits.count.counted("outfit")
        ].formatted(.list(type: .and))
        var message = "Made \(backup.createdAt.formatted(date: .long, time: .shortened)), with \(contents)."

        if !isEmpty {
            message += " Replacing deletes anything that isn't in the backup."
            if backup.currencyCode != CurrencyManager.shared.selectedCurrencyCode {
                message += " Its prices are in \(backup.currencyCode) and won't be converted if you only add what's missing."
            }
        }
        return message
    }

    private func restore(_ backup: WardrobeBackup, mode: WardrobeBackup.RestoreMode) {
        do {
            let result = try backup.restore(into: modelContext, mode: mode)
            if mode == .replace { backup.restorePreferences() }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            outcome = restoredOutcome(result, mode: mode)
        } catch {
            outcome = Outcome(
                title: "Couldn't restore the backup",
                message: "Your wardrobe hasn't changed. \(error.localizedDescription)"
            )
        }
    }

    private func restoredOutcome(_ result: WardrobeBackup.RestoreResult, mode: WardrobeBackup.RestoreMode) -> Outcome {
        if mode == .replace {
            return Outcome(title: "Wardrobe restored", message: "It now matches the backup.")
        }
        if result == .init() {
            return Outcome(title: "Nothing to add", message: "Everything in the backup is already in your wardrobe.")
        }
        let added = [
            result.garmentsAdded.counted("garment"),
            result.wearsAdded.counted("wear"),
            result.outfitsAdded.counted("outfit")
        ].formatted(.list(type: .and))
        return Outcome(title: "Backup added", message: "Added \(added).")
    }
}

/// Finished bytes on their way to the system's save panel.
nonisolated struct ExportedFile: FileDocument {
    static let readableContentTypes: [UTType] = [.wearCostBackup, .commaSeparatedText]

    let data: Data
    let type: UTType
    let name: String

    init(data: Data, type: UTType, name: String) {
        self.data = data
        self.type = type
        self.name = name
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
        type = configuration.contentType
        name = configuration.file.filename ?? ""
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

#Preview {
    NavigationStack {
        BackupView()
    }
    .modelContainer(SampleData.createSampleContainer())
}
