import SwiftUI
import InvoiceCore

struct PaywallView: View {
    @Environment(StoreManager.self) private var store
    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    Image(systemName: "doc.text.fill")
                        .font(.system(size: 58))
                        .foregroundStyle(.white)
                        .frame(width: 110, height: 110)
                        .background(LinearGradient(colors: [Color.brand, Color.brand.opacity(0.75)], startPoint: .top, endPoint: .bottom),
                                    in: RoundedRectangle(cornerRadius: 26))
                        .padding(.top, 8)
                    VStack(spacing: 8) {
                        Text("QuoteRight Pro").font(.largeTitle.weight(.bold))
                        Text("Pay once. Your invoices never get locked.")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(Color.brand)
                            .multilineTextAlignment(.center)
                        if library.library.quota.remaining == 0 {
                            Text("You've used your 5 free documents.").foregroundStyle(.secondary)
                        }
                    }

                    VStack(alignment: .leading, spacing: 16) {
                        Text("Included with Pro").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                        benefit("infinity", "Unlimited estimates & invoices",
                                "Your first 5 documents are free. Pro unlocks as many as you need, and they never get locked behind a subscription.")
                        benefit("tablecells", "CSV export",
                                "Send documents and line items to Excel, Numbers or your accountant.")
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))

                    VStack(alignment: .leading, spacing: 16) {
                        Text("On the free plan").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                        benefit("bolt.fill", "Write estimates faster",
                                "Trade presets, Add by Voice, and photo markup are included before you buy Pro.")
                        benefit("signature", "Get paid your way",
                                "Payment links and QR codes, deposits, on-site signatures, and a full backup — no purchase required.")
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))

                    Text("No account or server. Your client list stays on your iPhone.")
                        .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    Text("Compare: invoice apps often charge $7–22 a month. Pro is a single payment.")
                        .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 24)
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 10) {
                    Button {
                        Task { if await store.purchase() { dismiss() } }
                    } label: {
                        Group {
                            if store.purchaseState == .purchasing {
                                ProgressView().tint(.white)
                            } else {
                                Text("Unlock Pro for \(store.displayPrice)")
                            }
                        }
                        .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(store.isPro)
                    if store.purchaseState == .pending {
                        Text("Waiting for approval…").font(.footnote).foregroundStyle(.secondary)
                    }
                    if case .failed(let message) = store.purchaseState {
                        Text(message).font(.footnote).foregroundStyle(.red)
                    }
                    HStack {
                        Text("One-time purchase").font(.footnote).foregroundStyle(.secondary)
                        Spacer()
                        Button("Restore Purchase") { Task { await store.restorePurchases() } }.font(.footnote)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 10)
                .background(.bar)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Not Now") { dismiss() } }
            }
            .onChange(of: store.isPro) { _, isPro in if isPro { dismiss() } }
        }
    }

    private func benefit(_ symbol: String, _ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol).font(.title3).foregroundStyle(Color.brand).frame(width: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}
