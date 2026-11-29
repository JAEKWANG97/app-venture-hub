import SwiftUI
import InvoiceCore

struct DocumentListView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(StoreManager.self) private var store

    enum Filter: String, CaseIterable, Identifiable {
        case all, estimates, invoices, unpaid
        var id: String { rawValue }
        var title: String {
            switch self {
            case .all: return String(localized: "All")
            case .estimates: return String(localized: "Estimates")
            case .invoices: return String(localized: "Invoices")
            case .unpaid: return String(localized: "Unpaid")
            }
        }
    }

    @State private var path: [UUID] = []
    @State private var filter: Filter = .all
    @State private var search = ""
    @State private var showPaywall = false
    @State private var didApplyScreenshot = false

    private var now: Date { Date() }

    private var documents: [Document] {
        library.library.documents.filter { doc in
            switch filter {
            case .all: break
            case .estimates: if doc.kind != .estimate { return false }
            case .invoices: if doc.kind != .invoice { return false }
            case .unpaid:
                let s = doc.effectiveStatus(asOf: now)
                if doc.kind != .invoice || !(s == .sent || s == .overdue || s == .partial) { return false }
            }
            guard !search.isEmpty else { return true }
            let client = library.client(doc.clientID)?.name ?? ""
            return doc.number.localizedCaseInsensitiveContains(search)
                || doc.title.localizedCaseInsensitiveContains(search)
                || client.localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                summarySection
                Section {
                    Picker("Show", selection: $filter) {
                        ForEach(Filter.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
                if documents.isEmpty {
                    emptyState
                } else {
                    Section {
                        ForEach(documents) { doc in
                            NavigationLink(value: doc.id) { DocumentRow(document: doc, now: now) }
                        }
                        .onDelete { offsets in
                            offsets.map { documents[$0].id }.forEach(library.delete)
                        }
                    }
                }
            }
            .searchable(text: $search, prompt: Text("Search client, job or number"))
            .navigationTitle("Documents")
            .navigationDestination(for: UUID.self) { id in
                DocumentEditorView(documentID: id, path: $path)
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button { create(.estimate) } label: { Label("New Estimate", systemImage: "doc.badge.plus") }
                        Button { create(.invoice) } label: { Label("New Invoice", systemImage: "doc.text.fill") }
                    } label: {
                        Label("New", systemImage: "plus.circle.fill").font(.title3)
                    }
                }
            }
            .sheet(isPresented: $showPaywall) { PaywallView() }
            .onAppear(perform: applyScreenshotScene)
        }
    }

    @ViewBuilder private var summarySection: some View {
        let currency = library.profile.currencyCode
        let outstanding = library.library.outstanding(asOf: now)[currency] ?? (0, 0)
        Section {
            HStack(spacing: 12) {
                SummaryTile(title: String(localized: "Unpaid"), value: Fmt.money(outstanding.open + outstanding.overdue, currency), tint: .blue)
                SummaryTile(title: String(localized: "Overdue"), value: Fmt.money(outstanding.overdue, currency), tint: outstanding.overdue > 0 ? .red : .secondary)
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            if !store.isPro {
                Button { showPaywall = true } label: {
                    HStack {
                        Image(systemName: "gift")
                        Text("\(library.library.quota.remaining) of \(library.library.quota.limit) free documents left")
                        Spacer()
                        Text("Pro").fontWeight(.semibold)
                    }
                    .font(.subheadline)
                }
            }
        }
    }

    private var emptyState: some View {
        Section {
            VStack(spacing: 12) {
                Image(systemName: "doc.text.magnifyingglass").font(.system(size: 44)).foregroundStyle(Color.brand)
                Text("No documents yet").font(.headline)
                Text("Write an estimate on site, turn it into an invoice with one tap, and send it as a PDF.")
                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button { create(.estimate) } label: { Text("New Estimate").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent)
            }
            .padding(.vertical, 24)
        }
    }

    private func create(_ kind: DocumentKind) {
        guard library.canCreate(isPro: store.isPro) else { showPaywall = true; return }
        if let doc = library.create(kind, isPro: store.isPro) { path.append(doc.id) }
    }

    private func applyScreenshotScene() {
        guard !didApplyScreenshot, let scene = ScreenshotMode.scene else { return }
        didApplyScreenshot = true
        switch scene {
        case .documents, .backup: break
        case .paywall: showPaywall = true
        case .estimate, .presets, .voice, .markup:
            if let id = ScreenshotMode.featuredEstimateID { path = [id] }
        case .pdf, .payments, .signature:
            if let id = ScreenshotMode.featuredInvoiceID { path = [id] }
        }
    }
}

struct SummaryTile: View {
    let title: String
    let value: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Text(value).font(.title3.weight(.bold)).foregroundStyle(tint).lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
    }
}

struct DocumentRow: View {
    @Environment(LibraryStore.self) private var library
    let document: Document
    let now: Date

    var body: some View {
        let status = document.effectiveStatus(asOf: now)
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: document.kind == .estimate ? "doc.plaintext" : "doc.text.fill")
                .font(.title3)
                .foregroundStyle(document.kind == .estimate ? Color.brandDark : Color.brand)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text(library.client(document.clientID)?.name ?? String(localized: "No client"))
                    .font(.headline).lineLimit(1)
                Text(document.title.isEmpty ? document.number : "\(document.number) · \(document.title)")
                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                if let due = document.dueDate {
                    Text("\(Labels.dueLabel(document.kind)) \(Fmt.date(due))")
                        .font(.caption).foregroundStyle(status == .overdue ? .red : .secondary)
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 6) {
                Text(Fmt.money(document.totals.total, document.currencyCode)).font(.headline.monospacedDigit())
                StatusBadge(status: status)
            }
        }
        .padding(.vertical, 2)
    }
}
