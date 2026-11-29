import SwiftUI
import InvoiceCore

struct LineItemEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var item: LineItem
    let currencyCode: String
    let onSave: (LineItem) -> Void

    init(item: LineItem, currencyCode: String, onSave: @escaping (LineItem) -> Void) {
        _item = State(initialValue: item)
        self.currencyCode = currencyCode
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Item (e.g. Faucet replacement)", text: $item.title)
                    TextField("Description (optional)", text: $item.detail, axis: .vertical).lineLimit(1...4)
                }
                Section {
                    HStack {
                        Text("Quantity")
                        DecimalField("1", value: $item.quantity)
                    }
                    HStack {
                        Text("Unit")
                        TextField("hr, ea, sq ft", text: $item.unit).multilineTextAlignment(.trailing)
                    }
                    HStack {
                        Text("Unit price")
                        DecimalField("0.00", value: $item.unitPrice)
                    }
                    Toggle("Taxable", isOn: $item.taxable)
                } footer: {
                    Text("Turn off tax for labor or services that are not taxed where you work.")
                }
                Section {
                    HStack {
                        Text("Line total").font(.headline)
                        Spacer()
                        Text(Fmt.money(Money.round(item.quantity * item.unitPrice, currencyCode: currencyCode), currencyCode))
                            .font(.headline).monospacedDigit()
                    }
                }
            }
            .navigationTitle("Item")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { onSave(item); dismiss() }
                        .disabled(item.title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .presentationDetents([.large])
    }
}

struct TaxLineEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var tax: TaxLine
    let onSave: (TaxLine) -> Void

    init(tax: TaxLine, onSave: @escaping (TaxLine) -> Void) {
        _tax = State(initialValue: tax)
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name (e.g. Sales Tax, VAT, GST)", text: $tax.name)
                    HStack {
                        Text("Tax rate")
                        DecimalField("0", value: $tax.ratePercent)
                    }
                    Toggle("Compound (tax on tax)", isOn: $tax.compound)
                } footer: {
                    Text("Compound taxes are charged on the subtotal plus the taxes listed above them. Most taxes are not compound.")
                }
            }
            .navigationTitle("Tax")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { onSave(tax); dismiss() } }
            }
        }
        .presentationDetents([.medium])
    }
}

/// "Add Tax" menu: region presets first (device region), then the rest.
struct TaxPresetMenu: View {
    let onAdd: (TaxLine) -> Void

    var body: some View {
        Menu {
            Button("Custom Tax") { onAdd(TaxLine(name: String(localized: "Tax"), ratePercent: 0)) }
            ForEach(TaxPresets.presets(for: TaxRegion.forRegionCode(Locale.current.region?.identifier))) { preset in
                Button(preset.ratePercent == 0 && preset.region == "US" ? Labels.preset(preset.label)
                       : Labels.preset(preset.label) + " " + Fmt.number(preset.ratePercent) + "%") {
                    onAdd(TaxLine(name: TaxNames.localized(preset.name), ratePercent: preset.ratePercent, compound: preset.compound))
                }
            }
        } label: {
            Label("Add Tax", systemImage: "percent")
        }
    }
}

struct PresetPickerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(LibraryStore.self) private var library
    let currencyCode: String
    let onAdd: ([LineItem]) -> Void

    @State private var trade: Trade = .handyman
    @State private var picked: Set<String> = []

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Trade", selection: $trade) {
                        ForEach(Trade.allCases) { t in
                            Label(Labels.trade(t), systemImage: t.symbolName).tag(t)
                        }
                    }
                }
                Section {
                    ForEach(TradePresets.items(for: trade)) { preset in
                        Button {
                            if picked.contains(preset.title) { picked.remove(preset.title) } else { picked.insert(preset.title) }
                        } label: {
                            HStack {
                                Image(systemName: picked.contains(preset.title) ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(picked.contains(preset.title) ? Color.brand : Color.secondary)
                                    .font(.title3)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(Labels.preset(preset.title))
                                    Text(subtitle(preset)).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if currencyCode == "USD", preset.unitPriceUSD > 0 {
                                    Text(Fmt.money(preset.unitPriceUSD, "USD")).monospacedDigit().foregroundStyle(.secondary)
                                }
                            }
                        }
                        .foregroundStyle(.primary)
                    }
                } footer: {
                    Text("Prices are starting points. Edit any line after adding it.")
                }
            }
            .navigationTitle("Presets")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add \(picked.count)") {
                        let lines = TradePresets.items(for: trade).filter { picked.contains($0.title) }.map {
                            $0.makeLine(currencyCode: currencyCode, localizedTitle: Labels.preset($0.title), localizedUnit: Labels.preset($0.unit))
                        }
                        onAdd(lines)
                        dismiss()
                    }
                    .disabled(picked.isEmpty)
                }
            }
            .onAppear {
                trade = library.profile.trade
                if ScreenshotMode.scene == .presets {
                    picked = Set(TradePresets.items(for: trade).prefix(4).map(\.title).filter { $0 != "Service call / trip charge" })
                }
            }
            .onChange(of: trade) { _, _ in if ScreenshotMode.scene == nil { picked = [] } }
        }
    }

    private func subtitle(_ preset: PresetItem) -> String {
        let unit = Labels.preset(preset.unit)
        return preset.taxable ? String(localized: "per \(unit)") : String(localized: "per \(unit) · no tax")
    }
}

struct ClientPickerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(LibraryStore.self) private var library
    @Binding var selected: UUID?
    @State private var newClient: Client?
    @State private var search = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { newClient = Client(name: "") } label: { Label("New Client", systemImage: "person.badge.plus") }
                }
                Section {
                    ForEach(filtered) { client in
                        Button {
                            selected = client.id
                            dismiss()
                        } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(client.name)
                                    if !client.address.isEmpty {
                                        Text(client.address).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                }
                                Spacer()
                                if client.id == selected { Image(systemName: "checkmark").foregroundStyle(Color.brand) }
                            }
                        }
                        .foregroundStyle(.primary)
                    }
                }
            }
            .searchable(text: $search)
            .navigationTitle("Choose Client")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                if selected != nil {
                    ToolbarItem(placement: .destructiveAction) { Button("No Client") { selected = nil; dismiss() } }
                }
            }
            .sheet(item: $newClient) { client in
                ClientEditorView(client: client) { saved in
                    library.upsert(saved)
                    selected = saved.id
                    dismiss()
                }
            }
        }
    }

    private var filtered: [Client] {
        let all = library.library.clients.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        guard !search.isEmpty else { return all }
        return all.filter { $0.name.localizedCaseInsensitiveContains(search) || $0.address.localizedCaseInsensitiveContains(search) }
    }
}
