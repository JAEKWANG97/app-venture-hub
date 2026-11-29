import SwiftUI
import InvoiceCore

struct ClientsView: View {
    @Environment(LibraryStore.self) private var library
    @State private var editing: Client?
    @State private var search = ""
    @State private var didApplyScreenshot = false

    private var clients: [Client] {
        let all = library.library.clients.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        guard !search.isEmpty else { return all }
        return all.filter { $0.name.localizedCaseInsensitiveContains(search) || $0.phone.contains(search) || $0.address.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        NavigationStack {
            List {
                if clients.isEmpty {
                    ContentUnavailableView("No clients yet", systemImage: "person.2",
                                           description: Text("Add a client once and pick them on every estimate and invoice."))
                }
                ForEach(clients) { client in
                    Button { editing = client } label: { ClientRow(client: client) }
                        .foregroundStyle(.primary)
                }
                .onDelete { offsets in offsets.map { clients[$0].id }.forEach(library.deleteClient) }
            }
            .searchable(text: $search)
            .navigationTitle("Clients")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { editing = Client(name: "") } label: { Label("New Client", systemImage: "person.badge.plus") }
                }
            }
            .sheet(item: $editing) { client in
                ClientEditorView(client: client) { library.upsert($0) }
            }
            .onAppear {
                guard !didApplyScreenshot else { return }
                didApplyScreenshot = true
                if ScreenshotMode.scene == .clientDetail, let id = ScreenshotMode.featuredClientID,
                   let client = library.library.clients.first(where: { $0.id == id }) {
                    editing = client
                }
            }
        }
    }
}

struct ClientRow: View {
    @Environment(LibraryStore.self) private var library
    let client: Client

    var body: some View {
        let docs = library.library.documents.filter { $0.clientID == client.id }
        HStack {
            Image(systemName: "person.crop.circle.fill").font(.title2).foregroundStyle(Color.brand.opacity(0.8))
            VStack(alignment: .leading, spacing: 2) {
                Text(client.name).font(.headline)
                Text(client.address.isEmpty ? client.phone : client.address)
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Text("\(docs.count) docs").font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct ClientEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var client: Client
    let onSave: (Client) -> Void

    init(client: Client, onSave: @escaping (Client) -> Void) {
        _client = State(initialValue: client)
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name or company", text: $client.name).textContentType(.name)
                    TextField("Email", text: $client.email)
                        .keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                    TextField("Phone", text: $client.phone).keyboardType(.phonePad)
                    TextField("Job site / billing address", text: $client.address, axis: .vertical).lineLimit(1...4)
                }
                Section("Notes") {
                    TextField("Gate code, pets, preferences", text: $client.notes, axis: .vertical).lineLimit(2...6)
                }
            }
            .navigationTitle("Client")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { onSave(client); dismiss() }
                        .disabled(client.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}
