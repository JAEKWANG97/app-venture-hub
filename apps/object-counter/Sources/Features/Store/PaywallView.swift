import SwiftUI
import CounterCore

/// One-time Pro unlock. Shown only in context (free counts used up, or CSV export tapped).
struct PaywallView: View {
    let feature: ProFeature
    @Environment(StoreManager.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    Image(systemName: "number.circle.fill")
                        .font(.system(size: 72))
                        .foregroundStyle(Color.accentColor)
                        .padding(.top, 24)
                    VStack(spacing: 8) {
                        Text("Bundle Counter Pro")
                            .font(.largeTitle.weight(.bold))
                        Text(headline)
                            .font(.title3)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    VStack(alignment: .leading, spacing: 16) {
                        benefit("infinity", "Unlimited counts", "Count every bundle on every delivery, no limits.")
                        benefit("tablecells", "CSV export", "Send counts, dates and memos to Excel, Numbers or Sheets.")
                        benefit("lock.shield", "100% offline", "Photos never leave your iPhone. No account, no server.")
                        benefit("checkmark.seal", "One-time purchase", "Pay once. No subscription.")
                    }
                    .padding(20)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))

                    Button {
                        Task {
                            if await store.purchase() { dismiss() }
                        }
                    } label: {
                        Group {
                            if store.purchaseState == .purchasing {
                                ProgressView()
                            } else {
                                Text("Unlock Pro for \(store.displayPrice)")
                            }
                        }
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 54)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(store.purchaseState == .purchasing)

                    if store.purchaseState == .pending {
                        Text("Waiting for approval…").font(.footnote).foregroundStyle(.secondary)
                    }
                    if case .failed(let reason) = store.purchaseState {
                        Text(reason).font(.footnote).foregroundStyle(.red)
                    }

                    Button("Restore Purchase") {
                        Task { await store.restorePurchases() }
                    }
                    .font(.subheadline)
                    if let message = store.lastMessage {
                        Text(message).font(.footnote).foregroundStyle(.secondary)
                    }
                    Text("Counts are estimates. Always spot-check before signing for a delivery.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Not Now") { dismiss() }
                }
            }
            .onChange(of: store.isPro) { _, isPro in
                if isPro { dismiss() }
            }
        }
    }

    private var headline: LocalizedStringKey {
        switch feature {
        case .unlimitedCounts: return "You've used your free counts."
        case .csvExport: return "Export your session as a CSV report."
        }
    }

    private func benefit(_ icon: String, _ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(Color.accentColor)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}
