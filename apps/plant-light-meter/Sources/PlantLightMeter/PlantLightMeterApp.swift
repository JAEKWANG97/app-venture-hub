import Foundation
import LightMeterCore
import StoreKit
import SwiftUI

@main
struct PlantLightMeterApp: App {
    var body: some Scene {
        WindowGroup {
            NavigationStack {
                #if DEBUG && targetEnvironment(simulator)
                if let scene = ScreenshotScene.requested {
                    ScreenshotContent(scene: scene)
                } else {
                    MeterView()
                }
                #else
                MeterView()
                #endif
            }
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

    #if DEBUG && targetEnvironment(simulator)
    private let screenshot: ScreenshotScene?
    init(screenshot: ScreenshotScene? = nil) {
        self.screenshot = screenshot
        _store = StateObject(wrappedValue: ProStore(observeTransactions: screenshot == nil))
        if let screenshot {
            _luxText = State(initialValue: screenshot == .dli ? "5400" : "10000")
            _hoursText = State(initialValue: screenshot == .dli ? "12" : "")
            _sample = State(initialValue: true)
        }
    }
    #else
    init() {}
    #endif

    private var isScreenshot: Bool {
        #if DEBUG && targetEnvironment(simulator)
        return screenshot != nil
        #else
        return false
        #endif
    }

    private var hasPro: Bool {
        #if DEBUG && targetEnvironment(simulator)
        if let screenshot { return screenshot == .dli }
        #endif
        return store.hasPro
    }

    private var permittedSource: LightSource {
        hasPro || source == .daylight || source == .unknown ? source : .unknown
    }

    private func localHistory() throws -> HistoryStore {
        let directory = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                    appropriateFor: nil, create: true)
        return HistoryStore(file: directory.appendingPathComponent("plant-light-history.json"))
    }

    private func saveReading() {
        guard hasPro, !sample, let lux,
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
        MeterReading(lux: lux, hours: hasPro ? hours : nil, source: permittedSource, kind: .manual)
    }

    var body: some View {
        Form {
            Section {
                TextField("Lux", text: $luxText)
                    .keyboardType(.decimalPad)
                    .focused($focusedField, equals: .lux)
                    .accessibilityLabel("Lux from your light meter")
                    .onChange(of: luxText) { _, value in
                        if !isScreenshot && MeterInput.decimal(value, locale: locale) != 10_000 { sample = false }
                    }
                if !luxText.isEmpty && lux == nil { Text("Enter a lux value from 0 to 200,000 without grouping separators.") }
                if lux == 0 { Text("Zero lux is a valid no-light input.") }
                Picker("Light source", selection: $source) {
                    ForEach(hasPro ? LightSource.allCases : [.daylight, .unknown]) { source in
                        Text(localized(source.name)).tag(source)
                    }
                }
                if !isScreenshot {
                    Button("Try sample input (10,000 lux)") {
                        luxText = "10000"
                        source = .daylight
                        sample = true
                        focusedField = nil
                    }
                    if sample { Text("Sample value, not a measurement.") }
                }
            } header: {
                Text("Manual input")
            } footer: {
                Text("Enter lux from your own light meter. No phone measurement is performed here.")
            }

            Section {
                if !hasPro, let value = reading.ppfd {
                    LightEstimateCard(title: "Estimated PPFD", icon: "sun.max",
                                      value: MeterInput.format(value, locale: locale, fractionDigits: 1),
                                      unit: "µmol/m²/s", minimumHeight: 282, purchaseNote: nil)
                } else {
                    LabeledContent("Estimated PPFD") {
                        if let value = reading.ppfd {
                            Text("\(MeterInput.format(value, locale: locale, fractionDigits: 1)) µmol/m²/s")
                                .accessibilityLabel("\(MeterInput.format(value, locale: locale, fractionDigits: 1)) micromoles per square meter per second")
                        } else {
                            Text("Not available")
                        }
                    }
                }
                if permittedSource.k == nil {
                    Text("PPFD and DLI are unavailable for unknown, mixed, LED or specialty sources.")
                } else if !isScreenshot {
                    Text(localized(permittedSource.conditions)).foregroundStyle(.secondary)
                    if let url = permittedSource.source.flatMap(URL.init(string:)) { Link("Example coefficient source", destination: url) }
                }
            } header: {
                Text("Estimate")
            }

            dliSection
            if !isScreenshot {
                historySection
                proSection
                Section("Camera") {
                    NavigationLink("Camera comparison") { CameraView() }
                }
            }
        }
        .navigationTitle("SproutGauge")
        .task {
            guard !isScreenshot else { return }
            loadHistory()
            await store.load()
        }
        .onChange(of: store.hasPro) { _, owned in
            if !owned && source != .daylight && source != .unknown { source = .unknown }
        }
        .onChange(of: scenePhase) { _, phase in
            if !isScreenshot && phase == .active { Task { await store.refreshEntitlements() } }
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
        if hasPro {
            Section {
                LabeledContent("Light hours per day") {
                    TextField("Light hours per day", text: $hoursText)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .focused($focusedField, equals: .hours)
                }
                if !hoursText.isEmpty && hours == nil { Text("Enter a number from 0 to 24 hours.") }
                if let value = reading.projectedDLI {
                    if isScreenshot {
                        LightEstimateCard(title: "Projected DLI", icon: "clock",
                                          value: MeterInput.format(value, locale: locale, fractionDigits: 2),
                                          unit: "mol/m²/day", minimumHeight: 242,
                                          purchaseNote: "Pro purchase required")
                    } else {
                        LabeledContent("Projected DLI") {
                            Text("\(MeterInput.format(value, locale: locale, fractionDigits: 2)) mol/m²/day")
                                .accessibilityLabel("\(MeterInput.format(value, locale: locale, fractionDigits: 2)) moles per square meter per day")
                        }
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
        if hasPro || !records.isEmpty || historyError != nil {
            Section("On-device history") {
                if hasPro {
                    TextField("Location label (optional)", text: $location)
                    Button("Save manual reading", action: saveReading)
                        .disabled(lux == nil || sample || (!hoursText.isEmpty && hours == nil))
                }
                if !records.isEmpty {
                    NavigationLink("View saved readings (\(records.count))") {
                        SavedReadingsView(records: records)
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
        Section("SproutGauge Pro") {
            if hasPro {
                Text("Pro is unlocked.")
            } else if let product = store.product {
                ProPurchaseOffer(price: product.displayPrice, disabled: store.isBusy) {
                    Task { await store.purchase() }
                }
            } else if store.hasLoaded {
                Text("Purchases unavailable. Manual daylight estimates still work.")
                Button("Retry product lookup") { Task { await store.load() } }.disabled(store.isBusy)
            } else if store.isBusy {
                ProgressView("Checking purchases")
            }
            Button("Restore Purchases") { Task { await store.restore() } }.disabled(store.isBusy)
            if let message = store.message, !hasPro { Text(message) }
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
        .navigationTitle("SproutGauge · Settings")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private func localized(_ key: String) -> String {
    NSLocalizedString(key, comment: "")
}

private struct SavedReadingsView: View {
    @Environment(\.locale) private var locale
    let records: [MeasurementRecord]
    var purchaseNote: LocalizedStringKey? = nil

    var body: some View {
            List {
            if let purchaseNote {
                Label(purchaseNote, systemImage: "lock")
                    .font(.subheadline.weight(.semibold))
            }
            ForEach(records) { record in
                VStack(alignment: .leading, spacing: 6) {
                    Text(record.locationLabel.isEmpty ? localized("Unlabeled location") : record.locationLabel)
                        .font(.headline)
                    Text(record.recordedAt, format: .dateTime.year().month().day().hour().minute())
                    Text("\(localized(record.sourceName)) · \(localized("Manual input"))")
                    if let lux = record.lux {
                        Text("\(MeterInput.format(lux, locale: locale, fractionDigits: 1)) lux")
                    }
                    if let ppfd = record.ppfd {
                        Text("\(MeterInput.format(ppfd, locale: locale, fractionDigits: 1)) µmol/m²/s · \(localized("Estimated PPFD"))")
                    }
                    if let dli = record.projectedDLI, let hours = record.hours {
                        Text("\(MeterInput.format(dli, locale: locale, fractionDigits: 2)) mol/m²/day · \(MeterInput.format(hours, locale: locale, fractionDigits: 2)) h")
                    }
                }
            }
        }
            .navigationTitle("SproutGauge · Saved readings")
            .navigationBarTitleDisplayMode(.inline)
    }
}

private struct LightEstimateCard: View {
    let title: LocalizedStringKey
    let icon: String
    let value: String
    let unit: String
    let minimumHeight: CGFloat
    let purchaseNote: LocalizedStringKey?
    @ScaledMetric(relativeTo: .largeTitle) private var resultSize: CGFloat = 66

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon).font(.headline)
            if let purchaseNote {
                Label(purchaseNote, systemImage: "lock")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.white.opacity(0.14), in: Capsule())
            }
            Spacer(minLength: 20)
            Text(value)
                .font(.system(size: resultSize, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(verbatim: unit)
                .font(.title3.weight(.medium))
        }
        .foregroundStyle(.white)
        .padding(26)
        .frame(maxWidth: .infinity, minHeight: minimumHeight, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 24)
                .fill(LinearGradient(colors: [
                    Color(red: 0.06, green: 0.29, blue: 0.22),
                    Color(red: 0.15, green: 0.43, blue: 0.30),
                ], startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .accessibilityElement(children: .combine)
    }
}

private struct ProPurchaseOffer: View {
    let price: String?
    let disabled: Bool
    let purchase: @MainActor () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: "leaf.fill")
                    .font(.system(size: 35, weight: .semibold))
                    .accessibilityHidden(true)
                Text("One-time purchase")
                    .font(.title2.weight(.semibold))
            }
            .foregroundStyle(.white)
            .padding(24)
            .frame(maxWidth: .infinity, minHeight: 165, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 22)
                    .fill(LinearGradient(colors: [
                        Color(red: 0.06, green: 0.29, blue: 0.22),
                        Color(red: 0.15, green: 0.43, blue: 0.30),
                    ], startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            feature("More light presets", "Use supported sources beyond daylight.", icon: "lightbulb")
            feature("Projected DLI", "Estimate a daily light total from the hours you enter.", icon: "clock")
            feature("On-device history", "Save manual readings and compare them later.", icon: "list.bullet.rectangle")
        }
        .padding(.vertical, 20)
        Button { purchase() } label: {
            if let price {
                Text("Unlock Pro") + Text(verbatim: " · \(price)")
            } else {
                Text("Unlock Pro")
            }
        }
        .font(.headline)
        .padding(.vertical, 13)
        .disabled(disabled)
    }

    private func feature(_ title: LocalizedStringKey, _ detail: LocalizedStringKey, icon: String) -> some View {
        HStack(alignment: .top, spacing: 15) {
            Image(systemName: icon)
                .font(.title3)
                .frame(width: 44, height: 44)
                .foregroundStyle(Color(red: 0.10, green: 0.37, blue: 0.25))
                .background(Color(red: 0.91, green: 0.96, blue: 0.92), in: RoundedRectangle(cornerRadius: 12))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.title3.weight(.semibold))
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG && targetEnvironment(simulator)
private enum ScreenshotScene: String {
    case measurement, dli, history, paywall

    static var requested: Self? {
        let args = ProcessInfo.processInfo.arguments
        guard let flag = args.firstIndex(of: "-screenshotScene"), flag + 1 < args.count else { return nil }
        return Self(rawValue: args[flag + 1])
    }
}

private struct ScreenshotContent: View {
    let scene: ScreenshotScene
    private var korean: Bool { Bundle.main.preferredLocalizations.first == "ko" }

    var body: some View {
        switch scene {
        case .measurement, .dli:
            MeterView(screenshot: scene)
        case .history:
            SavedReadingsView(records: sampleRecords, purchaseNote: "Saving readings requires Pro")
        case .paywall:
            Form {
                Section {
                    ProPurchaseOffer(price: korean ? "US$6.99" : "$6.99", disabled: false, purchase: {})
                    Button("Restore Purchases") {}
                }
            }
            .navigationTitle("SproutGauge Pro")
        }
    }

    private var sampleRecords: [MeasurementRecord] {
        let noon = Date(timeIntervalSince1970: 1_795_867_200)
        return [
            MeasurementRecord(manualLux: 5_400, hours: 12, source: .daylight,
                              location: korean ? "몬스테라 · 창가" : "Monstera · window", recordedAt: noon),
            MeasurementRecord(manualLux: 8_500, hours: 10, source: .daylight,
                              location: korean ? "바질 · 선반" : "Basil · shelf", recordedAt: noon.addingTimeInterval(-86_400)),
            MeasurementRecord(manualLux: 10_000, hours: 8, source: .daylight,
                              location: korean ? "고무나무 · 거실" : "Rubber plant · living room", recordedAt: noon.addingTimeInterval(-172_800)),
        ].compactMap { $0 }
    }
}
#endif
