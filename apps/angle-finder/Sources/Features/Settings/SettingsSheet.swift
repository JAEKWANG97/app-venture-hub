import SwiftUI
import TrueAngleCore

struct SettingsSheet: View {
    @Environment(StoreManager.self) private var store
    @Environment(CalibrationStore.self) private var calibration
    @Environment(PaywallCoordinator.self) private var paywall
    @Environment(OnboardingStore.self) private var onboarding
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @AppStorage(Preferences.unitKey) private var preferredUnit: AngleUnit = .degrees
    @AppStorage(Preferences.reflexKey) private var preferReflex = false
    @AppStorage(Preferences.hapticsKey) private var hapticsEnabled = true

    var body: some View {
        NavigationStack {
            Form {
                proSection

                Section("Measurement") {
                    Picker("Angle unit", selection: unitBinding) {
                        Text("Degrees (°)").tag(AngleUnit.degrees)
                        Text(store.isPro ? "Radians (rad)" : "Radians (rad) · Pro").tag(AngleUnit.radians)
                        Text(store.isPro ? "Slope (%)" : "Slope (%) · Pro").tag(AngleUnit.slopePercent)
                    }
                    Toggle(isOn: reflexBinding) {
                        Text(store.isPro ? "Show reflex angle (360° − θ)" : "Show reflex angle (360° − θ) · Pro")
                    }
                    Toggle("Haptic feedback", isOn: $hapticsEnabled)
                }

                Section {
                    LabeledContent("Status") {
                        Text(calibration.isCalibrated ? "Calibrated" : "Factory zero")
                    }
                    Button("Reset Calibration", role: .destructive) {
                        calibration.reset()
                    }
                    .disabled(!calibration.isCalibrated)
                } header: {
                    Text("Calibration")
                } footer: {
                    Text("Use Zero Calibration on the Level tab to treat any reference surface as 0°.")
                }

                Section("Purchases") {
                    Button {
                        Task { await store.restorePurchases() }
                    } label: {
                        HStack {
                            Text("Restore Purchase")
                            if store.isRestoring { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(store.isRestoring)
                }

                Section("Support") {
                    Button("Show Welcome Tour") {
                        dismiss()
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(350))
                            onboarding.reset()
                        }
                    }
                    Button("Send Feedback") {
                        let subject = "TrueAngle \(AppInfo.version) (\(AppInfo.build)) feedback"
                            .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
                        if let url = URL(string: "mailto:\(AppInfo.feedbackEmail)?subject=\(subject)") {
                            openURL(url)
                        }
                    }
                }

                Section {
                    LabeledContent("Privacy", value: String(localized: "Data Not Collected"))
                    LabeledContent("Network", value: String(localized: "100% Offline"))
                    LabeledContent("Version", value: "\(AppInfo.version) (\(AppInfo.build))")
                } header: {
                    Text("About")
                } footer: {
                    Text("TrueAngle has no accounts, ads, analytics or servers. Measurements never leave your iPhone.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .alert(
                Text("TrueAngle"),
                isPresented: Binding(get: { store.lastMessage != nil }, set: { if !$0 { store.clearMessage() } })
            ) {
                Button("OK", role: .cancel) { store.clearMessage() }
            } message: {
                Text(store.lastMessage ?? "")
            }
        }
    }

    @ViewBuilder
    private var proSection: some View {
        Section {
            if store.isPro {
                Label("TrueAngle Pro is unlocked. Thank you!", systemImage: "checkmark.seal.fill")
                    .foregroundStyle(.green)
            } else {
                Button {
                    openPaywall(.unlimitedPhotoMeasurements)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Unlock Pro Forever — \(store.displayPrice)")
                            .font(.headline)
                        Text("One-time · No Subscription · 100% Offline")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var unitBinding: Binding<AngleUnit> {
        Binding(
            get: { PaywallPolicy.effectiveUnit(preferred: preferredUnit, isPro: store.isPro) },
            set: { newValue in
                if let feature = ProFeature.required(for: newValue), !store.isPro {
                    openPaywall(feature)
                } else {
                    preferredUnit = newValue
                }
            }
        )
    }

    private var reflexBinding: Binding<Bool> {
        Binding(
            get: { preferReflex && store.isPro },
            set: { newValue in
                if newValue, !store.isPro {
                    openPaywall(.reflexAngle)
                } else {
                    preferReflex = newValue
                }
            }
        )
    }

    /// The paywall sheet lives on the root view, so close Settings first.
    private func openPaywall(_ feature: ProFeature) {
        dismiss()
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            paywall.require(feature, isPro: store.isPro)
        }
    }
}
