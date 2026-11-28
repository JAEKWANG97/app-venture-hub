import Foundation
import LightMeterCore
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
    private enum Field: Hashable { case lux, hours }
    @FocusState private var focusedField: Field?
    @State private var luxText = ""
    @State private var hoursText = ""
    @State private var source: LightSource = .daylight
    @State private var sample = false

    private var lux: Double? {
        MeterInput.decimal(luxText, locale: locale).flatMap { (0...200_000).contains($0) ? $0 : nil }
    }
    private var hours: Double? {
        MeterInput.decimal(hoursText, locale: locale).flatMap { (0...24).contains($0) ? $0 : nil }
    }
    private var reading: MeterReading {
        MeterReading(lux: lux, hours: hours, source: source, kind: .manual)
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
                    ForEach(LightSource.allCases) { source in Text(source.name).tag(source) }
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
                if source.k == nil {
                    Text("PPFD and DLI are unavailable for unknown, mixed, LED or specialty sources.")
                } else {
                    Text(source.conditions).foregroundStyle(.secondary)
                    if let url = source.source.flatMap(URL.init(string:)) { Link("Example coefficient source", destination: url) }
                }
            } header: {
                Text("Estimate")
            }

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

            Section("Camera") {
                NavigationLink("Camera comparison") { CameraView() }
            }
        }
        .navigationTitle("Plant Light Meter")
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { focusedField = nil }
            }
        }
    }
}
