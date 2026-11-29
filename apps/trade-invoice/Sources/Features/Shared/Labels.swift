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
        case .partial: return String(localized: "Partial")
        case .paid: return String(localized: "Paid")
        case .overdue: return String(localized: "Overdue")
        }
    }

    static func statusColor(_ status: DocumentStatus) -> Color {
        switch status {
        case .draft: return .secondary
        case .sent: return .blue
        case .accepted: return .teal
        case .partial: return .orange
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

    /// Localized label for a stored unit code (`ea` → 개, `hr` → 시간). Custom units pass through.
    static func unit(_ code: String) -> String {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return trimmed }
        let canon = UnitCode.canonical(trimmed)
        return String(localized: String.LocalizationValue(canon))
    }

    /// Edit a stored unit code through its localized label; writes a canonical code back.
    static func unitBinding(_ unit: Binding<String>) -> Binding<String> {
        Binding(
            get: { Labels.unit(unit.wrappedValue) },
            set: { newValue in
                unit.wrappedValue = UnitCode.canonical(newValue, preserving: unit.wrappedValue)
            }
        )
    }

    static func dueLabel(_ kind: DocumentKind) -> String {
        kind == .invoice ? String(localized: "Due") : String(localized: "Valid until")
    }

    static func paymentKind(_ kind: PaymentKind) -> String {
        switch kind {
        case .venmo: return String(localized: "Venmo")
        case .paypal: return String(localized: "PayPal")
        case .cashApp: return String(localized: "Cash App")
        case .zelle: return String(localized: "Zelle")
        case .stripe: return String(localized: "Stripe")
        case .square: return String(localized: "Square")
        case .check: return String(localized: "Check")
        case .other: return String(localized: "Other")
        }
    }

    static func paymentSymbol(_ kind: PaymentKind) -> String {
        switch kind {
        case .venmo, .paypal, .cashApp, .zelle: return "link"
        case .stripe, .square: return "creditcard"
        case .check: return "banknote"
        case .other: return "ellipsis.circle"
        }
    }

    static func paymentValuePrompt(_ kind: PaymentKind) -> String {
        switch kind {
        case .venmo: return String(localized: "Venmo username")
        case .paypal: return String(localized: "PayPal.me name or link")
        case .cashApp: return String(localized: "Cash App $Cashtag")
        case .zelle: return String(localized: "Zelle name, phone or email")
        case .stripe: return String(localized: "Stripe payment link")
        case .square: return String(localized: "Square payment link")
        case .check: return String(localized: "Check payable to…")
        case .other: return String(localized: "Instructions")
        }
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
