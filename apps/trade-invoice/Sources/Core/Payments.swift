import Foundation

/// How a tradesperson takes payment. QuoteRight never processes cards or holds funds;
/// it only stores the business's own links and records what was received.
public enum PaymentKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case venmo, paypal, cashApp, zelle, stripe, square, check, other

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .venmo: return "Venmo"
        case .paypal: return "PayPal"
        case .cashApp: return "Cash App"
        case .zelle: return "Zelle"
        case .stripe: return "Stripe"
        case .square: return "Square"
        case .check: return "Check"
        case .other: return "Other"
        }
    }

    /// These three become QR codes on the PDF when a URL can be built.
    public var printsQRCode: Bool {
        switch self {
        case .venmo, .paypal, .cashApp: return true
        default: return false
        }
    }
}

/// A payment method saved on the business profile (Venmo handle, PayPal.me, Cash App tag,
/// Zelle name/phone, a Stripe or Square payment link, check instructions, or a custom note).
public struct SavedPaymentMethod: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var kind: PaymentKind
    /// Handle, tag, URL, phone, email, or free-text instructions.
    public var value: String
    public var note: String
    public var enabled: Bool

    public init(id: UUID = UUID(), kind: PaymentKind, value: String = "", note: String = "", enabled: Bool = true) {
        self.id = id
        self.kind = kind
        self.value = value
        self.note = note
        self.enabled = enabled
    }

    /// A tappable pay URL, if one can be derived. Values that already start with https:// are used as-is.
    public var payURL: URL? {
        Self.payURL(kind: kind, value: value)
    }

    public static func payURL(kind: PaymentKind, value: String) -> URL? {
        let raw = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return nil }
        if let url = URL(string: raw), let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" {
            return url
        }
        switch kind {
        case .venmo:
            let handle = raw.trimmingCharacters(in: CharacterSet(charactersIn: "@"))
            return URL(string: "https://venmo.com/u/\(handle)")
        case .paypal:
            var handle = raw
            if let range = handle.range(of: "paypal.me/", options: .caseInsensitive) {
                handle = String(handle[range.upperBound...])
            }
            handle = handle.trimmingCharacters(in: CharacterSet(charactersIn: "/@"))
            return URL(string: "https://paypal.me/\(handle)")
        case .cashApp:
            var tag = raw
            if tag.hasPrefix("$") { tag.removeFirst() }
            if let range = tag.range(of: "cash.app/", options: .caseInsensitive) {
                tag = String(tag[range.upperBound...])
                if tag.hasPrefix("$") { tag.removeFirst() }
            }
            return URL(string: "https://cash.app/$\(tag)")
        case .stripe, .square:
            return nil
        case .zelle, .check, .other:
            return nil
        }
    }
}

/// One deposit or partial payment recorded against a document.
public struct PaymentRecord: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var date: Date
    @DecimalString public var amount: Decimal
    /// Display name of the method ("Venmo", "Zelle", "Check", …).
    public var method: String
    public var note: String
    public var isDeposit: Bool

    public init(id: UUID = UUID(), date: Date, amount: Decimal, method: String, note: String = "", isDeposit: Bool = false) {
        self.id = id
        self.date = date
        self.amount = amount
        self.method = method
        self.note = note
        self.isDeposit = isDeposit
    }
}

public enum PaymentError: Error, Equatable, Sendable {
    case notPositive
    case exceedsBalance
}

/// On-site client signature (image file + printed name + date). Remote/e-mail signing is out of scope.
public struct DocumentSignature: Codable, Equatable, Sendable {
    public var imageFileName: String
    public var printedName: String
    public var signedAt: Date

    public init(imageFileName: String, printedName: String, signedAt: Date) {
        self.imageFileName = imageFileName
        self.printedName = printedName
        self.signedAt = signedAt
    }
}

/// Running payment totals for a document. Line items and tax are never changed by a payment.
public struct PaymentSummary: Equatable, Sendable {
    public let currencyCode: String
    public let total: Decimal
    public let amountPaid: Decimal
    public let balanceDue: Decimal

    public init(total: Decimal, payments: [PaymentRecord], currencyCode: String) {
        self.currencyCode = currencyCode
        let scale = Money.minorUnits(for: currencyCode)
        let t = Money.round(total, scale: scale)
        self.total = t
        let paid = Money.round(payments.reduce(Decimal(0)) { $0 + $1.amount }, scale: scale)
        self.amountPaid = paid
        self.balanceDue = max(0, t - paid)
    }

    /// Rejects a non-positive amount, or one that would take `amountPaid` above `total`.
    public func validate(_ amount: Decimal) -> PaymentError? {
        let rounded = Money.round(amount, currencyCode: currencyCode)
        if rounded <= 0 { return .notPositive }
        if amountPaid + rounded > total { return .exceedsBalance }
        return nil
    }
}
