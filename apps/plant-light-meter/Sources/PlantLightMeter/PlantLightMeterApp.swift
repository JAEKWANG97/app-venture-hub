import Foundation
import LightMeterCore
import StoreKit
import SwiftUI

@main
struct PlantLightMeterApp: App {
    var body: some Scene {
        WindowGroup {
            NavigationStack { MeterView() }
        }
    }
}

private struct MeterView: View {
    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var store = ProStore()
    private enum Field: Hashable { case lux, hours }
    @FocusState private var focusedField: Field?
    @State private var luxText = ""
    @State private var hoursText = ""
    @State private var source: LightSource = .daylight
    @State private var sample = false
    @State private var location = ""
    @State private var records: [MeasurementRecord] = []
    @State private var historyError: String?
    @State private var confirmDelete = false

    private var permittedSource: LightSource {
        store.hasPro || source == .daylight || source == .unknown ? source : .unknown
    }

    private func localHistory() throws -> HistoryStore {
        let directory = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                    appropriateFor: nil, create: true)
        return HistoryStore(file: directory.appendingPathComponent("plant-light-history.json"))
    }

    private func saveReading() {
        guard store.hasPro, !sample, let lux,
              hoursText.isEmpty || hours != nil,
              let record = MeasurementRecord(manualLux: lux, hours: hours, source: permittedSource,
                                             location: location) else { return }
        do {
            records = try localHistory().append(record)
            historyError = nil
        } catch { historyError = "Could not save this reading. Your previous history was not replaced." }
    }

    private func loadHistory() {
        do {
            records = try localHistory().load()
            historyError = nil
        } catch { historyError = "Could not open measurement history." }
    }

    private func deleteHistory() {
        do {
            try localHistory().deleteAll()
            records = []
            historyError = nil
        } catch { historyError = "Could not delete measurement history." }
    }

    private var lux: Double? {
        MeterInput.decimal(luxText, locale: locale).flatMap { (0...200_000).contains($0) ? $0 : nil }
    }
    private var hours: Double? {
        MeterInput.decimal(hoursText, locale: locale).flatMap { (0...24).contains($0) ? $0 : nil }
    }
    private var reading: MeterReading {
        MeterReading(lux: lux, hours: store.hasPro ? hours : nil, source: permittedSource, kind: .manual)
    }

    var body: some View {
        Form {
            Section {
                TextField("Lux", text: $luxText)
                    .keyboardType(.decimalPad)
                    .focused($focusedField, equals: .lux)
                    .accessibilityLabel("Lux from your light meter")
                    .onChange(of: luxText) { _, value in
                        if MeterInput.decimal(value, locale: locale) != 10_000 { sample = false }
                    }
                if !luxText.isEmpty && lux == nil { Text("Enter a lux value from 0 to 200,000 without grouping separators.") }
                if lux == 0 { Text("Zero lux is a valid no-light input.") }
                Picker("Light source", selection: $source) {
                    ForEach(store.hasPro ? LightSource.allCases : [.daylight, .unknown]) { source in
                        Text(source.name).tag(source)
                    }
                }
                Button("Try sample input (10,000 lux)") {
                    luxText = "10000"
                    source = .daylight
                    sample = true
                    focusedField = nil
                }
                if sample { Text("Sample value, not a measurement.") }
            } header: {
                Text("Manual input")
            } footer: {
                Text("Enter lux from your own light meter. No phone measurement is performed here.")
            }

            Section {
                LabeledContent("Estimated PPFD") {
                    if let value = reading.ppfd {
                        Text("\(MeterInput.format(value, locale: locale, fractionDigits: 1)) µmol/m²/s")
                            .accessibilityLabel("\(MeterInput.format(value, locale: locale, fractionDigits: 1)) micromoles per square meter per second")
                    } else {
                        Text("Not available")
                    }
                }
                if permittedSource.k == nil {
                    Text("PPFD and DLI are unavailable for unknown, mixed, LED or specialty sources.")
                } else {
                    Text(permittedSource.conditions).foregroundStyle(.secondary)
                    if let url = permittedSource.source.flatMap(URL.init(string:)) { Link("Example coefficient source", destination: url) }
                }
            } header: {
                Text("Estimate")
            }

            dliSection
            historySection
            proSection
            Section("Camera") {
                NavigationLink("Camera comparison") { CameraView() }
            }
        }
        .navigationTitle("Plant Light Meter")
        .task {
            loadHistory()
            await store.load()
        }
        .onChange(of: store.hasPro) { _, owned in
            if !owned && source != .daylight && source != .unknown { source = .unknown }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await store.refreshEntitlements() } }
        }
        .confirmationDialog("Delete all saved readings?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete all readings", role: .destructive, action: deleteHistory)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    MeterSettingsView()
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { focusedField = nil }
            }
        }
    }

    @ViewBuilder private var dliSection: some View {
        if store.hasPro {
            Section {
                TextField("Light hours per day", text: $hoursText)
                    .keyboardType(.decimalPad)
                    .focused($focusedField, equals: .hours)
                if !hoursText.isEmpty && hours == nil { Text("Enter a number from 0 to 24 hours.") }
                if let value = reading.projectedDLI {
                    LabeledContent("Projected DLI") {
                        Text("\(MeterInput.format(value, locale: locale, fractionDigits: 2)) mol/m²/day")
                            .accessibilityLabel("\(MeterInput.format(value, locale: locale, fractionDigits: 2)) moles per square meter per day")
                    }
                }
            } header: {
                Text("Projected DLI · assumes constant light")
            } footer: {
                Text("A single reading is not a measured daily total.")
            }
        }
    }

    @ViewBuilder private var historySection: some View {
        if store.hasPro || !records.isEmpty || historyError != nil {
            Section("On-device history") {
                if store.hasPro {
                    TextField("Location label (optional)", text: $location)
                    Button("Save manual reading", action: saveReading)
                        .disabled(lux == nil || sample || (!hoursText.isEmpty && hours == nil))
                }
                if !records.isEmpty {
                    NavigationLink("View saved readings (\(records.count))") {
                        List(records) { record in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(record.locationLabel.isEmpty ? "Unlabeled location" : record.locationLabel)
                                    .font(.headline)
                                Text(record.recordedAt, format: .dateTime.year().month().day().hour().minute())
                                Text("\(record.sourceName) · manual input")
                                if let lux = record.lux {
                                    Text("\(MeterInput.format(lux, locale: locale, fractionDigits: 1)) lux")
                                }
                                if let ppfd = record.ppfd {
                                    Text("\(MeterInput.format(ppfd, locale: locale, fractionDigits: 1)) µmol/m²/s estimated PPFD")
                                }
                                if let dli = record.projectedDLI, let hours = record.hours {
                                    Text("\(MeterInput.format(dli, locale: locale, fractionDigits: 2)) mol/m²/day projected · \(MeterInput.format(hours, locale: locale, fractionDigits: 2)) h")
                                }
                            }
                        }
                        .navigationTitle("Saved readings")
                    }
                }
                if !records.isEmpty || historyError != nil {
                    Button("Delete all readings", role: .destructive) { confirmDelete = true }
                }
                if let historyError { Text(historyError) }
            }
        }
    }

    @ViewBuilder private var proSection: some View {
        Section("Pro") {
            if store.hasPro {
                Text("Pro is unlocked.")
            } else if let product = store.product {
                Text("Unlock the listed light presets, projected DLI, and on-device history with one purchase.")
                Button("Unlock Pro · \(product.displayPrice)") {
                    Task { await store.purchase() }
                }
                .disabled(store.isBusy)
            } else if store.hasLoaded {
                Text("Purchases unavailable. Manual daylight estimates still work.")
                Button("Retry product lookup") { Task { await store.load() } }.disabled(store.isBusy)
            } else if store.isBusy {
                ProgressView("Checking purchases")
            }
            Button("Restore Purchases") { Task { await store.restore() } }.disabled(store.isBusy)
            if let message = store.message, !store.hasPro { Text(message) }
        }
    }
}

private struct MeterSettingsView: View {
    private let supportEmail = "zerome.dev@gmail.com"

    var body: some View {
        Form {
            Section {
                if let emailURL = URL(string: "mailto:\(supportEmail)") {
                    Link("Contact support", destination: emailURL)
                }
                Text(supportEmail)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            } header: {
                Text("Support")
            } footer: {
                Text("If no email app is configured, copy this address and use your preferred email service.")
            }
        }
        .navigationTitle("Settings")
    }
}
