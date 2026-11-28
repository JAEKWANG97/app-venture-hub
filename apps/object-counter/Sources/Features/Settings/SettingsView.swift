import SwiftUI
import CounterCore

struct SettingsView: View {
    @Environment(StoreManager.self) private var store
    @Environment(QuotaModel.self) private var quota
    @Environment(\.dismiss) private var dismiss
    @State private var showPaywall = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Pro") {
                    if store.isPro {
                        Label("Pro unlocked. Thank you!", systemImage: "checkmark.seal.fill")
                            .foregroundStyle(Color.accentColor)
                    } else {
                        Button {
                            showPaywall = true
                        } label: {
                            Label("Unlock Pro for \(store.displayPrice)", systemImage: "star.fill")
                        }
                        Text("\(quota.remaining) of \(quota.limit) free counts left")
                            .foregroundStyle(.secondary)
                    }
                    Button("Restore Purchase") {
                        Task { await store.restorePurchases() }
                    }
                    if let message = store.lastMessage {
                        Text(message).font(.footnote).foregroundStyle(.secondary)
                    }
                }

                Section {
                    tip("camera.viewfinder", "Shoot straight at the cut ends, filling the frame with the bundle.")
                    tip("sun.max", "Even light works best. Avoid strong glare and deep shadows.")
                    tip("crop", "Frame only one bundle so the background isn't counted.")
                    tip("circle.dashed", "Use Solid for rebar and bars, Hollow for pipe and conduit.")
                    tip("exclamationmark.circle", "Orange dots are uncertain. Check them before adding to the total.")
                } header: {
                    Text("Tips for accurate counts")
                } footer: {
                    Text("Counts are estimates. Always spot-check before signing for a delivery.")
                }

                Section("Support") {
                    Link(destination: URL(string: "mailto:\(AppInfo.supportEmail)?subject=Bundle%20Counter%20\(AppInfo.version)")!) {
                        Label("Email Support", systemImage: "envelope")
                    }
                    Link(destination: AppInfo.supportURL) {
                        Label("Help & FAQ", systemImage: "questionmark.circle")
                    }
                    Link(destination: AppInfo.privacyURL) {
                        Label("Privacy Policy", systemImage: "hand.raised")
                    }
                }

                Section {
                    LabeledContent("Version", value: "\(AppInfo.version) (\(AppInfo.build))")
                } footer: {
                    Text("Photos are processed on this iPhone only. No account, no tracking, no server.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $showPaywall) {
                PaywallView(feature: .unlimitedCounts)
                    .environment(store)
            }
        }
    }

    private func tip(_ icon: String, _ text: LocalizedStringKey) -> some View {
        Label {
            Text(text).font(.subheadline)
        } icon: {
            Image(systemName: icon).foregroundStyle(Color.accentColor)
        }
    }
}
