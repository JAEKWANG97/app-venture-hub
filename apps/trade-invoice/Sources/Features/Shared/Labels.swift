import SwiftUI
import InvoiceCore

/// Localized display names for core enums and preset strings.
enum Labels {
    static func kind(_ kind: DocumentKind) -> String {
        switch kind {
        case .estimate: return String(localized: "Estimate")
        case .invoice: return String(localized: "Invoice")
        }
    }

    /// Big heading printed on the PDF.
    static func pdfTitle(_ kind: DocumentKind) -> String {
        switch kind {
        case .estimate: return String(localized: "ESTIMATE")
        case .invoice: return String(localized: "INVOICE")
        }
    }

    static func status(_ status: DocumentStatus) -> String {
        switch status {
        case .draft: return String(localized: "Draft")
        case .sent: return String(localized: "Sent")
        case .accepted: return String(localized: "Accepted")
        case .paid: return String(localized: "Paid")
        case .overdue: return String(localized: "Overdue")
        }
    }

    static func statusColor(_ status: DocumentStatus) -> Color {
        switch status {
        case .draft: return .secondary
        case .sent: return .blue
        case .accepted: return .teal
        case .paid: return .green
        case .overdue: return .red
        }
    }

    static func trade(_ trade: Trade) -> String {
        switch trade {
        case .handyman: return String(localized: "Handyman")
        case .plumber: return String(localized: "Plumbing")
        case .electrician: return String(localized: "Electrical")
        case .landscaper: return String(localized: "Landscaping")
        case .cleaner: return String(localized: "Cleaning")
        }
    }

    /// Preset line titles / units / tax picker labels come from InvoiceCore in English and are
    /// looked up in the String Catalog at runtime (extract_strings.py adds them to the catalog).
    static func preset(_ english: String) -> String {
        guard !english.isEmpty else { return english }
        return String(localized: String.LocalizationValue(english))
    }

    static func dueLabel(_ kind: DocumentKind) -> String {
        kind == .invoice ? String(localized: "Due") : String(localized: "Valid until")
    }
}

struct StatusBadge: View {
    let status: DocumentStatus

    var body: some View {
        Text(Labels.status(status))
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .foregroundStyle(Labels.statusColor(status))
            .background(Labels.statusColor(status).opacity(0.14), in: Capsule())
    }
}

/// Cached formatters (NumberFormatter is expensive to create in list rows).
@MainActor
enum Fmt {
    private static var cache: [String: CurrencyFormatter] = [:]

    static func money(_ value: Decimal, _ currencyCode: String) -> String {
        if let f = cache[currencyCode] { return f.string(value) }
        let f = CurrencyFormatter(currencyCode: currencyCode)
        cache[currencyCode] = f
        return f.string(value)
    }

    static func number(_ value: Decimal) -> String { NumberText.string(value) }

    static func date(_ date: Date) -> String { date.formatted(date: .abbreviated, time: .omitted) }
}

/// Text field that edits a Decimal through a string, accepting "1,234.50" or "1.234,50".
struct DecimalField: View {
    let title: LocalizedStringKey
    @Binding var value: Decimal
    @State private var text: String = ""
    @FocusState private var focused: Bool

    init(_ title: LocalizedStringKey, value: Binding<Decimal>) {
        self.title = title
        _value = value
    }

    var body: some View {
        TextField(title, text: $text)
            .keyboardType(.decimalPad)
            .multilineTextAlignment(.trailing)
            .focused($focused)
            .onAppear { text = value == 0 ? "" : NumberText.string(value, maxFractionDigits: 4) }
            .onChange(of: text) { _, new in
                if let parsed = Money.parse(new) { value = parsed } else if new.isEmpty { value = 0 }
            }
            .onChange(of: focused) { _, isFocused in
                if !isFocused { text = value == 0 ? "" : NumberText.string(value, maxFractionDigits: 4) }
            }
    }
}
