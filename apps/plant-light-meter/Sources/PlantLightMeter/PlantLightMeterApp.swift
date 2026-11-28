import LightMeterCore
import SwiftUI

@main
struct PlantLightMeterApp: App {
    var body: some Scene {
        WindowGroup {
            NavigationStack {
                MeterView()
            }
        }
    }
}

private struct MeterView: View {
    @State private var lux: Double?

    private var ppfd: Double? {
        lux.flatMap {
            LightMath.ppfd(lux: $0, k: LightMath.daylightK)
        }
    }

    var body: some View {
        Form {
            Section {
                TextField("Lux", value: $lux, format: .number)
                    .keyboardType(.decimalPad)
                    .accessibilityLabel("Lux from your light meter")
                LabeledContent("Light source", value: "Daylight")
                LabeledContent("Estimated PPFD") {
                    if let ppfd {
                        HStack(spacing: 4) {
                            Text(ppfd, format: .number.precision(.fractionLength(0...1)))
                                .monospacedDigit()
                            Text("µmol/m²/s")
                        }
                    } else {
                        Text("Not available")
                    }
                }
            } header: {
                Text("Manual entry")
            } footer: {
                Text("Enter a lux reading from your own meter. This estimate is for daylight only. Do not use it for grow lamps.")
            }

            Section("Camera") {
                Label("Camera measurement is not available in this build", systemImage: "camera")
                Text("A validated device and diffuser profile is required before camera estimates can appear.")
                    .foregroundStyle(.secondary)
            }

            Section("Planned upgrade") {
                Label("More light profiles, estimated DLI, and local history", systemImage: "lock")
                Text("Purchases are not available in this build.")
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Plant Light Meter")
    }
}
