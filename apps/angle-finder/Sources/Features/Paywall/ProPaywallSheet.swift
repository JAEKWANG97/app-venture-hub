import StoreKit
import SwiftUI
import TrueAngleCore

/// One-time Pro unlock paywall. Shown only in context (4th photo, Zero Calibration,
/// Pro units / reflex angle, Save/Share) — never on launch. No subscriptions.
struct ProPaywallSheet: View {
    let trigger: ProFeature

    @Environment(StoreManager.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    hero
                    benefits
                    priceAndCTA
                    footer
                }
                .padding(24)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .symbolRenderingMode(.hierarchical)
                            .font(.title2)
                    }
                    .accessibilityLabel(Text("Close"))
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(store.purchaseState == .purchasing)
        .onChange(of: store.isPro) { _, isPro in
            if isPro { dismiss() }
        }
        .alert(
            Text("TrueAngle"),
            isPresented: Binding(
                get: { store.lastMessage != nil || failureMessage != nil },
                set: { if !$0 { store.clearMessage() } }
            )
        ) {
            Button("OK", role: .cancel) { store.clearMessage() }
        } message: {
            Text(failureMessage ?? store.lastMessage ?? "")
        }
    }

    private var failureMessage: String? {
        if case .failed(let message) = store.purchaseState { return message }
        return nil
    }

    // MARK: - Sections

    private var hero: some View {
        VStack(spacing: 12) {
            Image(systemName: "angle")
                .font(.system(size: 44, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 84, height: 84)
                .background(Color.accentColor.gradient, in: RoundedRectangle(cornerRadius: 22))
            Text(triggerContext)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.accentColor)
                .multilineTextAlignment(.center)
            Text("Unlock Pro — Pay Once, Own Forever")
                .font(.title.weight(.bold))
                .multilineTextAlignment(.center)
            Text("No weekly fees. No subscriptions. Just a precision tool that stays yours.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private var triggerContext: LocalizedStringKey {
        switch trigger {
        case .unlimitedPhotoMeasurements: return "You've used your 3 free photo measurements."
        case .zeroCalibration: return "Zero Calibration is a Pro feature."
        case .advancedUnits: return "Radians and slope (%) are Pro features."
        case .reflexAngle: return "Reflex angle is a Pro feature."
        case .export: return "Saving and sharing images is a Pro feature."
        }
    }

    private var benefits: some View {
        VStack(alignment: .leading, spacing: 18) {
            BenefitRow(
                systemImage: "photo.on.rectangle.angled",
                title: "Unlimited Photo Measurements",
                detail: "Import any photo and measure exact angles with precision zoom."
            )
            BenefitRow(
                systemImage: "scope",
                title: "Zero Calibration & All Units",
                detail: "Calibrate to any reference surface; switch between °, rad, and % slope."
            )
            BenefitRow(
                systemImage: "square.and.arrow.up",
                title: "Clean Annotated Exports",
                detail: "Save and share high-res angle images with zero watermarks."
            )
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 20))
    }

    private var priceAndCTA: some View {
        VStack(spacing: 12) {
            // `displayPrice` is StoreKit's localized price; "$4.99" is only a loading fallback.
            Text("One-time \(store.displayPrice) · No recurring charges")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            Button {
                Task { await store.purchase() }
            } label: {
                Group {
                    if store.purchaseState == .purchasing {
                        ProgressView().tint(.white)
                    } else {
                        Text("Unlock Pro Forever — \(store.displayPrice)")
                            .font(.headline)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.roundedRectangle(radius: 16))
            .disabled(store.purchaseState == .purchasing || store.isRestoring)

            if store.purchaseState == .pending {
                Text("Purchase pending approval. Pro unlocks automatically once approved.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 6) {
            Button {
                Task { await store.restorePurchases() }
            } label: {
                if store.isRestoring {
                    ProgressView().controlSize(.small)
                } else {
                    Text("Restore Purchase")
                }
            }
            .disabled(store.isRestoring || store.purchaseState == .purchasing)
            Text(verbatim: "·")
            Text("100% Offline")
            Text(verbatim: "·")
            Text("No Ads")
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
    }
}

private struct BenefitRow: View {
    let systemImage: String
    let title: LocalizedStringKey
    let detail: LocalizedStringKey

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: systemImage)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
