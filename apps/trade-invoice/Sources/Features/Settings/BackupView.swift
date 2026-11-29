import SwiftUI
import UniformTypeIdentifiers
import InvoiceCore

/// Export or restore a full on-device backup (JSON + photos + signatures) as one `.zip`.
struct BackupView: View {
    @Environment(LibraryStore.self) private var library
    @State private var share: ShareItem?
    @State private var showImporter = false
    @State private var pendingURL: URL?
    @State private var showRestoreOptions = false
    @State private var confirmOverwrite = false
    @State private var message: String?
    @State private var isWorking = false

    var body: some View {
        Form {
            Section {
                Button { export() } label: {
                    Label("Export Backup", systemImage: "square.and.arrow.up")
                }
                Button { showImporter = true } label: {
                    Label("Restore from Backup", systemImage: "square.and.arrow.down")
                }
            } footer: {
                Text("The backup is a zip file with your library, photos and signatures. Share it to Files, AirDrop or iCloud Drive. Restore can merge with what is already on this iPhone, or replace everything after a warning.")
            }
            if isWorking {
                Section { ProgressView("Working…") }
            }
            if let message {
                Section { Text(message).font(.footnote) }
            }
        }
        .navigationTitle("Backup")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .sheet(item: $share) { item in ActivityView(items: item.urls).ignoresSafeArea() }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.zip, .data], allowsMultipleSelection: false) { result in
            if case .success(let urls) = result, let url = urls.first {
                pendingURL = url
                showRestoreOptions = true
            }
        }
        .confirmationDialog("Restore Backup", isPresented: $showRestoreOptions, titleVisibility: .visible) {
            Button("Merge with existing data") { restore(.merge) }
            Button("Replace everything…", role: .destructive) { confirmOverwrite = true }
            Button("Cancel", role: .cancel) { pendingURL = nil }
        } message: {
            Text("Merge keeps documents already on this iPhone and adds new ones from the backup. Replace deletes what is here and loads the backup instead.")
        }
        .alert("Replace everything on this iPhone?", isPresented: $confirmOverwrite) {
            Button("Replace", role: .destructive) { restore(.overwrite) }
            Button("Cancel", role: .cancel) { pendingURL = nil }
        } message: {
            Text("This cannot be undone. Export a backup first if you might need this iPhone’s current documents, photos or signatures.")
        }
    }

    private func export() {
        isWorking = true
        do {
            let url = try library.exportBackup()
            share = ShareItem(urls: [url])
            message = String(localized: "Backup ready to share.")
        } catch {
            message = error.localizedDescription
        }
        isWorking = false
    }

    private func restore(_ mode: BackupArchive.RestoreMode) {
        guard let url = pendingURL else { return }
        pendingURL = nil
        isWorking = true
        do {
            try library.importBackup(from: url, mode: mode)
            message = mode == .merge
                ? String(localized: "Backup merged. Existing documents were kept; new ones were added.")
                : String(localized: "Backup restored. Previous data on this iPhone was replaced.")
        } catch {
            message = error.localizedDescription
        }
        isWorking = false
    }
}
