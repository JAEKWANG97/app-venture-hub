import SwiftUI
import PhotosUI
import InvoiceCore

struct SettingsView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(StoreManager.self) private var store
    @Environment(\.openURL) private var openURL
    @State private var showPaywall = false
    @State private var share: ShareItem?
    @State private var goBackup = false
    @State private var goProfile = false
    @State private var goMethods = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NavigationLink { BusinessProfileView() } label: {
                        HStack(spacing: 12) {
                            if let logo = library.image(named: library.profile.logoFileName) {
                                Image(uiImage: logo).resizable().scaledToFit().frame(width: 44, height: 44)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            } else {
                                Image(systemName: "building.2.crop.circle.fill").font(.system(size: 40)).foregroundStyle(Color.brand)
                            }
                            VStack(alignment: .leading) {
                                Text(library.profile.businessName.isEmpty ? String(localized: "Your Business") : library.profile.businessName)
                                    .font(.headline)
                                Text("Logo, contact details, tax & payment terms").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                Section {
                    NavigationLink { PaymentMethodsView() } label: {
                        Label("Payment Methods", systemImage: "link")
                    }
                    Button { goBackup = true } label: {
                        HStack {
                            Label("Backup & Restore", systemImage: "externaldrive")
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                        }
                    }
                    .foregroundStyle(.primary)
                } footer: {
                    Text("Save how clients pay you, and export a zip of everything on this iPhone.")
                }

                Section {
                    if store.isPro {
                        Label("Pro unlocked. Thank you!", systemImage: "checkmark.seal.fill").foregroundStyle(.green)
                    } else {
                        Button { showPaywall = true } label: {
                            Label("Unlock Pro for \(store.displayPrice)", systemImage: "lock.open.fill")
                        }
                        Text("\(library.library.quota.remaining) of \(library.library.quota.limit) free documents left")
                            .foregroundStyle(.secondary)
                    }
                    Button {
                        Task { await store.restorePurchases() }
                    } label: {
                        if store.isRestoring { ProgressView() } else { Text("Restore Purchase") }
                    }
                } header: {
                    Text("Pro")
                } footer: {
                    Text("Pay once. Your invoices never get locked.")
                }

                Section {
                    Button { exportCSV() } label: {
                        HStack {
                            Label("Export CSV (documents + line items)", systemImage: "tablecells")
                            if !store.isPro { Spacer(); Image(systemName: "lock.fill").foregroundStyle(.secondary) }
                        }
                    }
                } header: {
                    Text("Export")
                } footer: {
                    Text("Open in Excel, Numbers, Google Sheets or your bookkeeping app.")
                }

                Section("Support") {
                    Button("Email Support") {
                        let subject = "QuoteRight \(AppInfo.version) (\(AppInfo.build))".addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
                        if let url = URL(string: "mailto:\(AppInfo.supportEmail)?subject=\(subject)") { openURL(url) }
                    }
                    Link("Help & FAQ", destination: AppInfo.supportURL)
                    Link("Privacy Policy", destination: AppInfo.privacyURL)
                    LabeledContent("Version", value: "\(AppInfo.version) (\(AppInfo.build))")
                }

                Section {
                    Text("Everything stays on this iPhone. No account, no server, no tracking.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Settings")
            .navigationDestination(isPresented: $goBackup) { BackupView() }
            .navigationDestination(isPresented: $goProfile) { BusinessProfileView() }
            .navigationDestination(isPresented: $goMethods) { PaymentMethodsView() }
            .onAppear {
                switch ScreenshotMode.scene {
                case .backup: goBackup = true
                case .profile: goProfile = true
                case .paymentMethods: goMethods = true
                default: break
                }
            }
            .sheet(isPresented: $showPaywall) { PaywallView() }
            .sheet(item: $share) { item in ActivityView(items: item.urls).ignoresSafeArea() }
            .alert(store.lastMessage ?? "", isPresented: Binding(get: { store.lastMessage != nil }, set: { if !$0 { store.clearMessage() } })) {
                Button("OK", role: .cancel) { store.clearMessage() }
            }
        }
    }

    private func exportCSV() {
        guard store.isPro else { showPaywall = true; return }
        let stamp = Date().formatted(.iso8601.year().month().day())
        let docsURL = LibraryStore.exportURL(fileName: "documents-\(stamp).csv")
        let linesURL = LibraryStore.exportURL(fileName: "line-items-\(stamp).csv")
        do {
            try CSVExporter.documentsCSV(library.library, asOf: Date()).write(to: docsURL, atomically: true, encoding: .utf8)
            try CSVExporter.lineItemsCSV(library.library).write(to: linesURL, atomically: true, encoding: .utf8)
            share = ShareItem(urls: [docsURL, linesURL])
        } catch {}
    }
}

struct BusinessProfileView: View {
    @Environment(LibraryStore.self) private var library
    @State private var profile = BusinessProfile()
    @State private var logoItem: PhotosPickerItem?
    @State private var editingTax: TaxLine?
    @State private var loaded = false

    private var currencies: [String] {
        var list = Currencies.common
        if let device = Locale.current.currency?.identifier, !list.contains(device) { list.insert(device, at: 0) }
        if !list.contains(profile.currencyCode) { list.insert(profile.currencyCode, at: 0) }
        return list
    }

    var body: some View {
        Form {
            Section {
                HStack {
                    if let logo = library.image(named: profile.logoFileName) {
                        Image(uiImage: logo).resizable().scaledToFit().frame(height: 60)
                    } else {
                        Image(systemName: "photo.badge.plus").font(.largeTitle).foregroundStyle(.secondary)
                    }
                    Spacer()
                    PhotosPicker(selection: $logoItem, matching: .images) {
                        Text(profile.logoFileName == nil ? String(localized: "Add Logo") : String(localized: "Change Logo"))
                    }
                    if profile.logoFileName != nil {
                        Button("Remove", role: .destructive) { profile.logoFileName = nil }
                    }
                }
                .buttonStyle(.borderless)
            } header: {
                Text("Logo")
            }

            Section("Business") {
                TextField("Business name", text: $profile.businessName)
                TextField("Your name", text: $profile.ownerName)
                TextField("Phone", text: $profile.phone).keyboardType(.phonePad)
                TextField("Email", text: $profile.email).keyboardType(.emailAddress).textInputAutocapitalization(.never)
                TextField("Address", text: $profile.address, axis: .vertical).lineLimit(1...4)
                TextField("Website", text: $profile.website).keyboardType(.URL).textInputAutocapitalization(.never)
                TextField("License / VAT / ABN / GST number", text: $profile.registrationNumber)
                Picker("Trade", selection: $profile.trade) {
                    ForEach(Trade.allCases) { Text(Labels.trade($0)).tag($0) }
                }
            }

            Section {
                Picker("Currency", selection: $profile.currencyCode) {
                    ForEach(currencies, id: \.self) { code in
                        Text(verbatim: "\(code) · \(Locale.current.localizedString(forCurrencyCode: code) ?? code)").tag(code)
                    }
                }
                Stepper(value: $profile.paymentTermsDays, in: 0...120) {
                    Text("Payment due in \(profile.paymentTermsDays) days")
                }
                Stepper(value: $profile.estimateValidDays, in: 1...180) {
                    Text("Estimates valid for \(profile.estimateValidDays) days")
                }
            } header: {
                Text("Defaults for new documents")
            } footer: {
                Text("Existing documents keep their own currency and taxes.")
            }

            Section {
                ForEach(profile.defaultTaxes) { tax in
                    Button { editingTax = tax } label: {
                        HStack {
                            Text(tax.name)
                            Spacer()
                            Text(verbatim: Fmt.number(tax.ratePercent) + "%").foregroundStyle(.secondary)
                        }
                    }
                    .foregroundStyle(.primary)
                }
                .onDelete { profile.defaultTaxes.remove(atOffsets: $0) }
                TaxPresetMenu { profile.defaultTaxes.append($0) }
            } header: {
                Text("Default taxes")
            } footer: {
                Text("US: enter your combined state + local sales tax rate. Rates are a starting point, not tax advice.")
            }

            Section("Printed on every document") {
                TextField("Payment instructions (Zelle, check, bank transfer…)", text: $profile.paymentInstructions, axis: .vertical)
                    .lineLimit(2...6)
                TextField("Default notes / terms", text: $profile.defaultNotes, axis: .vertical).lineLimit(2...6)
            }
        }
        .navigationTitle("Business Profile")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .onAppear {
            if !loaded { profile = library.profile; loaded = true }
        }
        .onChange(of: profile) { _, new in if loaded { library.updateProfile(new) } }
        .onChange(of: logoItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data),
                   let name = library.saveImage(image, maxSide: 600, png: true) {
                    profile.logoFileName = name
                }
                logoItem = nil
            }
        }
        .sheet(item: $editingTax) { tax in
            TaxLineEditor(tax: tax) { saved in
                if let i = profile.defaultTaxes.firstIndex(where: { $0.id == saved.id }) { profile.defaultTaxes[i] = saved }
            }
        }
    }
}
