import SwiftUI
import InvoiceCore

struct PaywallView: View {
    @Environment(StoreManager.self) private var store
    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    private var quotaReached: Bool { library.library.quota.remaining == 0 }
    private var compactType: Bool { typeSize >= .accessibility1 }
    private var heroSize: CGFloat { compactType ? 64 : (quotaReached ? 76 : 84) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: compactType ? 12 : 14) {
                        Image(systemName: "doc.text.fill")
                            .font(.system(size: heroSize * 0.52))
                            .foregroundStyle(.white)
                            .frame(width: heroSize, height: heroSize)
                            .background(LinearGradient(colors: [Color.brand, Color.brand.opacity(0.75)], startPoint: .top, endPoint: .bottom),
                                        in: RoundedRectangle(cornerRadius: heroSize * 0.24))
                            .padding(.top, 4)
                        VStack(spacing: 6) {
                            Text("QuoteRight Pro").font(.largeTitle.weight(.bold))
                                .multilineTextAlignment(.center)
                            Text("Pay once. Your invoices never get locked.")
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(Color.brand)
                                .multilineTextAlignment(.center)
                            if quotaReached {
                                Text("You've used your 5 free documents.")
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center)
                            }
                        }

                        VStack(alignment: .leading, spacing: 12) {
                            Text("Included with Pro").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                            benefit("infinity", "Unlimited estimates & invoices",
                                    "Your first 5 documents are free. Pro unlocks as many as you need, and they never get locked behind a subscription.")
                            benefit("tablecells", "CSV export",
                                    "Send documents and line items to Excel, Numbers or your accountant.")
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))

                        VStack(alignment: .leading, spacing: 12) {
                            Text("On the free plan").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                            benefit("bolt.fill", "Write estimates faster",
                                    "Trade presets, Add by Voice, and photo markup are included before you buy Pro.")
                            benefit("signature", "Get paid your way",
                                    "Payment links and QR codes, deposits, on-site signatures, and a full backup — no purchase required.")
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))
                    }
                    .padding(.horizontal, 22)
                    .padding(.top, 4)
                    .padding(.bottom, 12)
                    .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)

                VStack(spacing: 6) {
                    Text("No account or server. Your client list stays on your iPhone.")
                    Text("Compare: invoice apps often charge $7–22 a month. Pro is a single payment.")
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 22)
                .padding(.top, 8)
                .padding(.bottom, 4)

                buyBar
            }
            .background(Color(.systemBackground))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Not Now") { dismiss() } }
            }
            .onChange(of: store.isPro) { _, isPro in if isPro { dismiss() } }
        }
    }

    private var buyBar: some View {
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
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(Color(.systemBackground), ignoresSafeAreaEdges: .bottom)
        .overlay(alignment: .top) { Divider() }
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
