import SwiftUI
import InvoiceCore

/// Settings list of the business's own pay-me links (Venmo, PayPal.me, Cash App, Zelle,
/// a Stripe or Square link, check or other). QuoteRight never processes the payment.
struct PaymentMethodsView: View {
    @Environment(LibraryStore.self) private var library
    @State private var methods: [SavedPaymentMethod] = []
    @State private var editing: SavedPaymentMethod?
    @State private var loaded = false

    var body: some View {
        List {
            Section {
                ForEach(methods) { method in
                    Button { editing = method } label: {
                        PaymentMethodRow(method: method)
                    }
                    .foregroundStyle(.primary)
                    .swipeActions {
                        Button(method.enabled ? "Turn Off" : "Turn On") {
                            toggle(method)
                        }
                        Button("Delete", role: .destructive) {
                            methods.removeAll { $0.id == method.id }
                        }
                    }
                }
                .onMove { methods.move(fromOffsets: $0, toOffset: $1) }
                Button { editing = SavedPaymentMethod(kind: .venmo) } label: {
                    Label("Add Payment Method", systemImage: "plus")
                }
            } footer: {
                Text("These appear on the invoice PDF. Venmo, PayPal and Cash App links are also printed as QR codes the client can scan. QuoteRight does not process payments or hold funds.")
            }
        }
        .navigationTitle("Payment Methods")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .onAppear {
            if !loaded { methods = library.profile.paymentMethods; loaded = true }
        }
        .onChange(of: methods) { _, new in
            guard loaded else { return }
            var profile = library.profile
            profile.paymentMethods = new
            library.updateProfile(profile)
        }
        .sheet(item: $editing) { method in
            PaymentMethodEditor(method: method) { saved in
                if let i = methods.firstIndex(where: { $0.id == saved.id }) {
                    methods[i] = saved
                } else {
                    methods.append(saved)
                }
            }
        }
    }

    private func toggle(_ method: SavedPaymentMethod) {
        guard let i = methods.firstIndex(where: { $0.id == method.id }) else { return }
        methods[i].enabled.toggle()
    }
}

struct PaymentMethodRow: View {
    let method: SavedPaymentMethod

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: Labels.paymentSymbol(method.kind))
                .font(.title3)
                .foregroundStyle(method.enabled ? Color.brand : .secondary)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(Labels.paymentKind(method.kind)).font(.headline)
                if !method.value.isEmpty {
                    Text(method.value).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                } else {
                    Text("Add a handle, link or note").font(.subheadline).foregroundStyle(.tertiary)
                }
            }
            Spacer()
            if !method.enabled {
                Text("Off").font(.caption).foregroundStyle(.secondary)
            } else if method.kind.printsQRCode, method.payURL != nil {
                Image(systemName: "qrcode").foregroundStyle(.secondary)
            }
        }
    }
}

struct PaymentMethodEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var method: SavedPaymentMethod
    var onSave: (SavedPaymentMethod) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Picker("Type", selection: $method.kind) {
                    ForEach(PaymentKind.allCases) { kind in
                        Text(Labels.paymentKind(kind)).tag(kind)
                    }
                }
                TextField(Labels.paymentValuePrompt(method.kind), text: $method.value, axis: .vertical)
                    .lineLimit(1...4)
                    .textInputAutocapitalization(method.kind == .stripe || method.kind == .square ? .never : .never)
                    .keyboardType(method.kind == .stripe || method.kind == .square ? .URL : .default)
                TextField("Note (optional)", text: $method.note, axis: .vertical)
                    .lineLimit(1...3)
                Toggle("Show on invoices", isOn: $method.enabled)
                if let url = method.payURL {
                    LabeledContent("Pay link") {
                        Text(url.absoluteString).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                    }
                    if method.kind.printsQRCode, let qr = PaymentQR.image(for: method, dimension: 200) {
                        HStack {
                            Spacer()
                            Image(uiImage: qr).interpolation(.none).resizable().frame(width: 140, height: 140)
                            Spacer()
                        }
                        .listRowBackground(Color.clear)
                    }
                }
            }
            .navigationTitle("Payment Method")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { onSave(method); dismiss() }.fontWeight(.semibold)
                }
            }
        }
    }
}
