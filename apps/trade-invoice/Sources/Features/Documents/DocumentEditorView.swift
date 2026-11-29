import SwiftUI
import PhotosUI
import InvoiceCore

struct DocumentEditorView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(StoreManager.self) private var store
    @Environment(\.dismiss) private var dismiss

    let documentID: UUID
    @Binding var path: [UUID]

    @State private var doc: Document?
    @State private var editingItem: LineItem?
    @State private var editingTax: TaxLine?
    @State private var showPresets = false
    @State private var showPreview = false
    @State private var showCamera = false
    @State private var showClientPicker = false
    @State private var confirmDelete = false
    @State private var photoSelection: [PhotosPickerItem] = []
    @State private var didApplyScreenshot = false
    @State private var showVoice = false
    @State private var screenshotVoiceItems: [ParsedLineItem]?
    @State private var editingPhoto: JobPhoto?
    @State private var showPayment = false
    @State private var showSignature = false
    @State private var confirmRevise = false
    @State private var paymentError: String?

    var body: some View {
        Group {
            if let binding = Binding($doc) {
                form(binding)
            } else {
                ContentUnavailableView("This document was deleted.", systemImage: "trash")
            }
        }
        .onAppear {
            if doc == nil { doc = library.document(documentID) }
            applyScreenshotScene()
        }
        .onChange(of: doc) { _, new in if let new { library.update(new) } }
        .toolbar(.hidden, for: .tabBar)
    }

    @ViewBuilder
    private func form(_ doc: Binding<Document>) -> some View {
        let d = doc.wrappedValue
        let totals = d.totals
        let status = d.effectiveStatus(asOf: Date())
        Form {
            if d.isAmountsLocked {
                Section {
                    Label("This document is signed. Amounts are locked.", systemImage: "lock.fill")
                    if let successor = d.successorID, let revision = library.document(successor) {
                        Button { path.append(successor) } label: {
                            Label(String(localized: "Open Revision \(revision.number)"), systemImage: "doc.badge.ellipsis")
                        }
                    } else {
                        Button { confirmRevise = true } label: {
                            Label("Revise…", systemImage: "square.on.square")
                        }
                    }
                }
            }

            Section {
                Button { showClientPicker = true } label: {
                    HStack {
                        Label(library.client(d.clientID)?.name ?? String(localized: "Choose Client"), systemImage: "person.crop.circle")
                            .foregroundStyle(d.clientID == nil ? Color.brand : Color.primary)
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                    }
                }
                TextField("Job (e.g. Kitchen faucet replacement)", text: doc.title)
                DatePicker(d.kind == .invoice ? String(localized: "Invoice date") : String(localized: "Estimate date"),
                           selection: doc.issueDate, displayedComponents: .date)
                DatePicker(Labels.dueLabel(d.kind), selection: Binding(
                    get: { doc.wrappedValue.dueDate ?? doc.wrappedValue.issueDate },
                    set: { doc.wrappedValue.dueDate = $0 }), displayedComponents: .date)
                Menu {
                    ForEach(d.availableStatuses, id: \.self) { s in
                        Button(Labels.status(s)) { doc.wrappedValue.setStatus(s, on: Date()) }
                    }
                } label: {
                    HStack {
                        Text("Status").foregroundStyle(.primary)
                        Spacer()
                        StatusBadge(status: status)
                    }
                }
            }

            if d.kind == .invoice || d.isAmountsLocked || !d.payments.isEmpty {
                PaymentsSection(document: d, onAdd: { showPayment = true }, onDelete: { payment in
                    try? library.removePayment(payment.id, from: d.id)
                    self.doc = library.document(d.id)
                })
            }

            Section {
                ForEach(d.items) { item in
                    Button { if !d.isAmountsLocked { editingItem = item } } label: { LineItemRow(item: item, total: totals.lineTotal(item), currency: d.currencyCode) }
                        .foregroundStyle(.primary)
                }
                .onDelete(perform: d.isAmountsLocked ? nil : { doc.wrappedValue.items.remove(atOffsets: $0) })
                .onMove(perform: d.isAmountsLocked ? nil : { doc.wrappedValue.items.move(fromOffsets: $0, toOffset: $1) })
                if !d.isAmountsLocked {
                    Button { editingItem = LineItem(title: "", quantity: 1) } label: { Label("Add Item", systemImage: "plus") }
                    Button { showVoice = true } label: { Label("Add by Voice", systemImage: "mic.fill") }
                    Button { showPresets = true } label: { Label("Add from \(Labels.trade(library.profile.trade)) Presets", systemImage: library.profile.trade.symbolName) }
                }
            } header: {
                Text("Items")
            }

            Section("Discount & Tax") {
                DiscountEditor(discount: doc.discount)
                ForEach(d.taxes) { tax in
                    Button { editingTax = tax } label: {
                        HStack {
                            Text(tax.name.isEmpty ? String(localized: "Tax") : tax.name)
                            Text(verbatim: Fmt.number(tax.ratePercent) + "%").foregroundStyle(.secondary)
                            if tax.compound { Image(systemName: "arrow.triangle.merge").foregroundStyle(.secondary) }
                            Spacer()
                            Text(Fmt.money(totals.taxes.first { $0.line.id == tax.id }?.amount ?? 0, d.currencyCode)).monospacedDigit()
                        }
                    }
                    .foregroundStyle(.primary)
                }
                .onDelete(perform: d.isAmountsLocked ? nil : { doc.wrappedValue.taxes.remove(atOffsets: $0) })
                if !d.isAmountsLocked {
                    TaxPresetMenu { doc.wrappedValue.taxes.append($0) }
                }
            }
            .disabled(d.isAmountsLocked)

            Section {
                TotalsRows(totals: totals, discountLabel: discountLabel(d.discount))
            }

            Section {
                PhotoStrip(photos: doc.photos, onEdit: { editingPhoto = $0 })
                HStack {
                    PhotosPicker(selection: $photoSelection, maxSelectionCount: 6, matching: .images) {
                        Label("Add Photos", systemImage: "photo.on.rectangle")
                    }
                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Spacer()
                        Button { showCamera = true } label: { Label("Camera", systemImage: "camera") }
                    }
                }
                .buttonStyle(.borderless)
            } header: {
                Text("Job-site photos")
            } footer: {
                Text("Tap a photo to draw arrows, circles or labels. Marked-up photos are printed on the PDF with their captions. The original is kept.")
            }

            Section("Notes") {
                TextField("Notes, warranty, scope", text: doc.notes, axis: .vertical)
                    .lineLimit(3...8)
            }

            Section {
                Button { showPreview = true } label: {
                    Label("Preview & Send PDF", systemImage: "paperplane.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())

                if d.signature == nil {
                    Button { showSignature = true } label: { Label("Collect Signature", systemImage: "signature") }
                } else if let sig = d.signature {
                    HStack {
                        Label("Signed by \(sig.printedName)", systemImage: "signature")
                        Spacer()
                        Text(sig.signedAt, format: .dateTime.month().day().year()).foregroundStyle(.secondary).font(.caption)
                    }
                }
                if d.kind == .estimate {
                    if let invID = d.convertedInvoiceID, library.document(invID) != nil {
                        Button { path.append(invID) } label: { Label("Open Invoice", systemImage: "doc.text.fill") }
                    } else {
                        Button { convert() } label: { Label("Convert to Invoice", systemImage: "arrow.right.doc.on.clipboard") }
                    }
                } else if d.effectiveStatus(asOf: Date()) != .paid {
                    Button { doc.wrappedValue.setStatus(.paid, on: Date()) } label: { Label("Mark as Paid", systemImage: "checkmark.seal.fill") }
                        .tint(.green)
                }
                Button(role: .destructive) { confirmDelete = true } label: { Label("Delete", systemImage: "trash") }
            }
        }
        .navigationTitle(d.number)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { showPreview = true } label: { Image(systemName: "square.and.arrow.up") }
                    .accessibilityLabel(Text("Preview & Send PDF"))
            }
            ToolbarItem(placement: .principal) {
                VStack(spacing: 0) {
                    Text(Labels.kind(d.kind)).font(.caption).foregroundStyle(.secondary)
                    Text(d.number).font(.headline)
                }
            }
        }
        .sheet(item: $editingItem) { item in
            LineItemEditor(item: item, currencyCode: d.currencyCode) { saved in
                if let i = doc.wrappedValue.items.firstIndex(where: { $0.id == saved.id }) {
                    doc.wrappedValue.items[i] = saved
                } else {
                    doc.wrappedValue.items.append(saved)
                }
            }
        }
        .sheet(item: $editingTax) { tax in
            TaxLineEditor(tax: tax) { saved in
                if let i = doc.wrappedValue.taxes.firstIndex(where: { $0.id == saved.id }) { doc.wrappedValue.taxes[i] = saved }
            }
        }
        .sheet(isPresented: $showPresets) {
            PresetPickerView(currencyCode: d.currencyCode) { doc.wrappedValue.items.append(contentsOf: $0) }
        }
        .sheet(isPresented: $showClientPicker) {
            ClientPickerView(selected: doc.clientID)
        }
        .fullScreenCover(isPresented: $showPreview) {
            PDFPreviewView(documentID: d.id) { sent in
                if sent, doc.wrappedValue.status == .draft { doc.wrappedValue.setStatus(.sent, on: Date()) }
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { image in
                if let name = library.saveImage(image) { doc.wrappedValue.photos.append(JobPhoto(originalFileName: name)) }
            }
            .ignoresSafeArea()
        }
        .onChange(of: photoSelection) { _, items in
            guard !items.isEmpty else { return }
            Task {
                for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data),
                       let name = library.saveImage(image) {
                        doc.wrappedValue.photos.append(JobPhoto(originalFileName: name))
                    }
                }
                photoSelection = []
            }
        }
        .sheet(isPresented: $showVoice) {
            VoiceEntryView(currencyCode: d.currencyCode) { lines in
                doc.wrappedValue.items.append(contentsOf: lines)
            }
        }
        .sheet(item: Binding(
            get: { screenshotVoiceItems.map { VoiceReviewSeed(items: $0) } },
            set: { screenshotVoiceItems = $0?.items }
        )) { seed in
            VoiceReviewSheet(items: seed.items, transcript: seed.transcript, currencyCode: d.currencyCode) { lines in
                doc.wrappedValue.items.append(contentsOf: lines)
            }
        }
        .fullScreenCover(item: $editingPhoto) { photo in
            if let original = library.image(named: photo.originalFileName) {
                PhotoMarkupView(original: original, photo: photo) { updated in
                    if let i = doc.wrappedValue.photos.firstIndex(where: { $0.id == updated.id }) {
                        doc.wrappedValue.photos[i] = updated
                    }
                }
            } else {
                Text("This photo could not be opened.").padding()
            }
        }
        .sheet(isPresented: $showPayment) {
            RecordPaymentView(document: d, savedMethods: library.profile.paymentMethods) { record in
                do {
                    try library.addPayment(to: d.id, record)
                    self.doc = library.document(d.id)
                } catch Library.LibraryError.payment(.exceedsBalance) {
                    paymentError = String(localized: "That amount is more than the balance due.")
                } catch {
                    paymentError = error.localizedDescription
                }
            }
        }
        .fullScreenCover(isPresented: $showSignature) {
            SignaturePadView(
                printedNameSeed: ScreenshotMode.scene == .signature
                    ? String(localized: "A. Johnson")
                    : (library.client(d.clientID)?.name ?? ""),
                seedNormalizedStrokes: ScreenshotMode.scene == .signature ? SignaturePadView.demoJohnsonStrokes : []
            ) { image, name, date in
                library.applySignature(to: d.id, image: image, printedName: name, signedAt: date)
                self.doc = library.document(d.id)
            }
        }
        .confirmationDialog("Create a revision?", isPresented: $confirmRevise, titleVisibility: .visible) {
            Button("Create Revision") {
                library.update(d)
                if let revision = library.revise(d.id) {
                    path.append(revision.id)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The signed document stays as it is. A new draft is created with the next revision number, ready to edit.")
        }
        .alert(paymentError ?? "", isPresented: Binding(get: { paymentError != nil }, set: { if !$0 { paymentError = nil } })) {
            Button("OK", role: .cancel) { paymentError = nil }
        }
        .confirmationDialog("Delete this document?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                let id = d.id
                self.doc = nil
                library.delete(id)
                dismiss()
            }
        }
    }

    private func discountLabel(_ discount: Discount) -> String {
        if case .percent(let p) = discount { return String(localized: "Discount") + " " + Fmt.number(p) + "%" }
        return String(localized: "Discount")
    }

    private func convert() {
        guard let current = doc else { return }
        library.update(current)
        if let inv = library.convertToInvoice(current.id) {
            doc = library.document(current.id)
            path.append(inv.id)
        }
    }

    private func applyScreenshotScene() {
        guard !didApplyScreenshot, let scene = ScreenshotMode.scene else { return }
        didApplyScreenshot = true
        switch scene {
        case .presets: showPresets = true
        case .pdf, .pdfPage2, .share: showPreview = true
        case .signature: showSignature = true
        case .itemEditor: editingItem = doc?.items.first
        case .recordPayment: showPayment = true
        case .voice:
            let phrase = String(localized: "water heater install fourteen fifty, labor three hours at one ten")
            screenshotVoiceItems = VoiceLineParser.parse(phrase, currencyCode: doc?.currencyCode ?? "USD")
        case .markup:
            if let photo = doc?.photos.first { editingPhoto = photo }
        default: break
        }
    }
}

struct LineItemRow: View {
    let item: LineItem
    let total: Decimal
    let currency: String

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title.isEmpty ? String(localized: "Untitled item") : item.title).lineLimit(2)
                HStack(spacing: 4) {
                    Text(verbatim: {
                        let unit = Labels.unit(item.unit)
                        return unit.isEmpty
                            ? "\(Fmt.number(item.quantity)) × \(Fmt.money(item.unitPrice, currency))"
                            : "\(Fmt.number(item.quantity)) \(unit) × \(Fmt.money(item.unitPrice, currency))"
                    }())
                    if !item.taxable { Text("· no tax") }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(Fmt.money(total, currency)).monospacedDigit()
        }
    }
}

struct TotalsRows: View {
    let totals: DocumentTotals
    let discountLabel: String

    var body: some View {
        row(String(localized: "Subtotal"), totals.subtotal)
        if totals.discount > 0 { row(discountLabel, -totals.discount) }
        ForEach(Array(totals.taxes.enumerated()), id: \.offset) { _, tax in
            row("\(tax.line.name) \(Fmt.number(tax.line.ratePercent))%", tax.amount)
        }
        HStack {
            Text("Total").font(.headline)
            Spacer()
            Text(Fmt.money(totals.total, totals.currencyCode)).font(.title3.weight(.bold)).monospacedDigit()
        }
    }

    private func row(_ title: String, _ value: Decimal) -> some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Text(Fmt.money(value, totals.currencyCode)).monospacedDigit()
        }
    }
}

struct DiscountEditor: View {
    @Binding var discount: Discount

    private enum Mode: String, CaseIterable { case none, percent, amount }

    private var mode: Mode {
        switch discount {
        case .none: return .none
        case .percent: return .percent
        case .amount: return .amount
        }
    }

    private var value: Binding<Decimal> {
        Binding(get: {
            switch discount {
            case .none: return 0
            case .percent(let v), .amount(let v): return v
            }
        }, set: { v in
            switch mode {
            case .none: break
            case .percent: discount = .percent(v)
            case .amount: discount = .amount(v)
            }
        })
    }

    var body: some View {
        Picker("Discount", selection: Binding(get: { mode }, set: { m in
            switch m {
            case .none: discount = .none
            case .percent: discount = .percent(value.wrappedValue)
            case .amount: discount = .amount(value.wrappedValue)
            }
        })) {
            Text("None").tag(Mode.none)
            Text(verbatim: "%").tag(Mode.percent)
            Text("Amount").tag(Mode.amount)
        }
        if mode != .none {
            HStack {
                Text(mode == .percent ? String(localized: "Percent off") : String(localized: "Discount amount"))
                DecimalField("0", value: value).id(mode)
            }
        }
    }
}

struct PhotoStrip: View {
    @Environment(LibraryStore.self) private var library
    @Binding var photos: [JobPhoto]
    var onEdit: (JobPhoto) -> Void

    var body: some View {
        if photos.isEmpty {
            Text("No photos yet").foregroundStyle(.secondary)
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(photos) { photo in
                        VStack(spacing: 4) {
                            ZStack(alignment: .topTrailing) {
                                Button { onEdit(photo) } label: {
                                    if let image = library.image(named: photo.displayFileName) {
                                        Image(uiImage: image).resizable().scaledToFill()
                                            .frame(width: 96, height: 96).clipShape(RoundedRectangle(cornerRadius: 10))
                                    } else {
                                        RoundedRectangle(cornerRadius: 10).fill(.quaternary).frame(width: 96, height: 96)
                                    }
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(Text("Markup Photo"))
                                if photo.markedUpFileName != nil {
                                    Image(systemName: "pencil.tip")
                                        .font(.caption2.weight(.bold))
                                        .padding(5)
                                        .background(.orange, in: Circle())
                                        .foregroundStyle(.white)
                                        .padding(6)
                                        .allowsHitTesting(false)
                                }
                                Button {
                                    if let i = photos.firstIndex(where: { $0.id == photo.id }) {
                                        photos.remove(at: i)
                                    }
                                } label: {
                                    Image(systemName: "xmark.circle.fill").symbolRenderingMode(.palette)
                                        .foregroundStyle(.white, .black.opacity(0.6)).font(.title3)
                                }
                                .buttonStyle(.borderless)
                                .padding(4)
                                .accessibilityLabel(Text("Remove photo"))
                            }
                            if !photo.caption.isEmpty {
                                Text(photo.caption).font(.caption2).lineLimit(2).frame(width: 96)
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }
}

/// Wraps canned voice-parser results for the screenshot review sheet.
struct VoiceReviewSeed: Identifiable {
    let id = UUID()
    var items: [ParsedLineItem]
    var transcript: String = String(localized: "water heater install fourteen fifty, labor three hours at one ten")
}
