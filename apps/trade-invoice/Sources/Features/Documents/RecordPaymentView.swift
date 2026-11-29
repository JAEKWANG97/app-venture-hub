import SwiftUI
import InvoiceCore

/// Records a deposit or partial payment against an estimate or invoice.
struct RecordPaymentView: View {
    @Environment(\.dismiss) private var dismiss
    let document: Document
    let savedMethods: [SavedPaymentMethod]
    var onSave: (PaymentRecord) -> Void

    @State private var amountText: String
    @State private var date: Date
    @State private var method: String
    @State private var note: String = ""
    @State private var isDeposit: Bool
    @State private var error: String?

    init(document: Document, savedMethods: [SavedPaymentMethod], onSave: @escaping (PaymentRecord) -> Void) {
        self.document = document
        self.savedMethods = savedMethods
        self.onSave = onSave
        let remaining = document.balanceDue
        _amountText = State(initialValue: remaining > 0 ? NumberText.string(remaining, maxFractionDigits: 2) : "")
        _date = State(initialValue: Date())
        let first = savedMethods.first(where: \.enabled)?.kind.displayName ?? String(localized: "Other")
        _method = State(initialValue: first)
        _isDeposit = State(initialValue: document.kind == .estimate)
    }

    private var methods: [String] {
        var list = savedMethods.filter(\.enabled).map { Labels.paymentKind($0.kind) }
        for extra in [String(localized: "Cash"), String(localized: "Check"), String(localized: "Other")] where !list.contains(extra) {
            list.append(extra)
        }
        if !list.contains(method) { list.insert(method, at: 0) }
        return list
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text("Amount")
                        Spacer()
                        TextField("0.00", text: $amountText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .monospacedDigit()
                            .frame(maxWidth: 160)
                    }
                    DatePicker("Date", selection: $date, displayedComponents: .date)
                    Picker("Method", selection: $method) {
                        ForEach(methods, id: \.self) { Text($0).tag($0) }
                    }
                    Toggle("This is a deposit", isOn: $isDeposit)
                    TextField("Note (optional)", text: $note)
                } footer: {
                    Text("Balance due \(Fmt.money(document.balanceDue, document.currencyCode)). Payments cannot exceed the document total.")
                }
                if let error {
                    Section { Text(error).foregroundStyle(.red) }
                }
            }
            .navigationTitle(isDeposit ? Text("Record Deposit") : Text("Record Payment"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.fontWeight(.semibold)
                }
            }
        }
    }

    private func save() {
        let raw = amountText.replacingOccurrences(of: ",", with: "")
        guard let amount = Decimal(string: raw, locale: Locale(identifier: "en_US_POSIX")) ?? Decimal(string: amountText) else {
            error = String(localized: "Enter a valid amount.")
            return
        }
        let record = PaymentRecord(date: date, amount: amount, method: method, note: note, isDeposit: isDeposit)
        do {
            // Validate against a copy so a bad amount never reaches the library.
            var copy = document
            _ = try copy.addPayment(record)
            onSave(record)
            dismiss()
        } catch PaymentError.exceedsBalance {
            error = String(localized: "That amount is more than the balance due.")
        } catch PaymentError.notPositive {
            error = String(localized: "Enter an amount greater than zero.")
        } catch {
            self.error = error.localizedDescription
        }
    }
}

struct PaymentsSection: View {
    let document: Document
    var onAdd: () -> Void
    var onDelete: (PaymentRecord) -> Void

    var body: some View {
        let paid = document.amountPaid
        let due = document.balanceDue
        Section {
            LabeledContent("Total") { Text(Fmt.money(document.totals.total, document.currencyCode)).monospacedDigit() }
            LabeledContent("Amount paid") { Text(Fmt.money(paid, document.currencyCode)).monospacedDigit() }
            LabeledContent("Balance due") {
                Text(Fmt.money(due, document.currencyCode))
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .foregroundStyle(due > 0 ? Color.brand : Color.green)
            }
            ForEach(document.payments) { payment in
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(payment.method)
                        Text(payment.date, format: .dateTime.year().month().day())
                            .font(.caption).foregroundStyle(.secondary)
                        if payment.isDeposit {
                            Text("Deposit").font(.caption2.weight(.semibold)).foregroundStyle(Color.brand)
                        }
                        if !payment.note.isEmpty {
                            Text(payment.note).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Text(Fmt.money(payment.amount, document.currencyCode)).monospacedDigit()
                }
            }
            .onDelete { offsets in
                offsets.map { document.payments[$0] }.forEach(onDelete)
            }
            if due > 0 {
                Button(action: onAdd) {
                    Label(document.kind == .estimate ? "Record Deposit" : "Record Payment", systemImage: "plus")
                }
            }
        } header: {
            Text("Payments")
        }
    }
}
