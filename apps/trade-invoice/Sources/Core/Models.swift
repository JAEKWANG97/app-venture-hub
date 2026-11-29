import Foundation

public enum DocumentKind: String, Codable, CaseIterable, Sendable {
    case estimate
    case invoice

    public var numberPrefix: String { self == .estimate ? "EST" : "INV" }
}

/// Stored status. `overdue` is never stored; it is derived from `dueDate` (see `effectiveStatus`).
public enum DocumentStatus: String, Codable, CaseIterable, Sendable {
    case draft
    case sent
    case accepted   // estimates only
    case paid       // invoices only
    case overdue    // derived, invoices only
}

public struct Client: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var email: String
    public var phone: String
    public var address: String
    public var notes: String

    public init(id: UUID = UUID(), name: String, email: String = "", phone: String = "", address: String = "", notes: String = "") {
        self.id = id
        self.name = name
        self.email = email
        self.phone = phone
        self.address = address
        self.notes = notes
    }
}

public struct LineItem: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var detail: String
    @DecimalString public var quantity: Decimal
    public var unit: String
    @DecimalString public var unitPrice: Decimal
    /// US: labour is often not subject to sales tax, so each line can opt out of tax.
    public var taxable: Bool

    public init(id: UUID = UUID(), title: String, detail: String = "", quantity: Decimal = 1, unit: String = "", unitPrice: Decimal = 0, taxable: Bool = true) {
        self.id = id
        self.title = title
        self.detail = detail
        self.quantity = quantity
        self.unit = unit
        self.unitPrice = unitPrice
        self.taxable = taxable
    }
}

public enum Discount: Codable, Equatable, Sendable {
    case none
    case percent(Decimal)
    case amount(Decimal)

    public var isNone: Bool { if case .none = self { return true } else { return false } }

    private enum CodingKeys: String, CodingKey { case type, value }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let type = try c.decode(String.self, forKey: .type)
        let value = try c.decodeIfPresent(DecimalString.self, forKey: .value)?.wrappedValue ?? 0
        switch type {
        case "percent": self = .percent(value)
        case "amount": self = .amount(value)
        default: self = .none
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .none: try c.encode("none", forKey: .type)
        case .percent(let v): try c.encode("percent", forKey: .type); try c.encode(DecimalString(wrappedValue: v), forKey: .value)
        case .amount(let v): try c.encode("amount", forKey: .type); try c.encode(DecimalString(wrappedValue: v), forKey: .value)
        }
    }
}

/// One tax row on the document, e.g. "Sales tax 8.875%", "VAT 20%", "GST 5%" + "PST 7%".
/// `compound` taxes are charged on the subtotal *plus* all non-compound taxes above them
/// (e.g. the historical Québec QST-on-GST rule); normal taxes are charged on the taxable base only.
public struct TaxLine: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    @DecimalString public var ratePercent: Decimal
    public var compound: Bool

    public init(id: UUID = UUID(), name: String, ratePercent: Decimal, compound: Bool = false) {
        self.id = id
        self.name = name
        self.ratePercent = ratePercent
        self.compound = compound
    }
}

public struct Document: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var kind: DocumentKind
    public var number: String
    public var clientID: UUID?
    public var title: String
    public var issueDate: Date
    /// Invoices: payment due date. Estimates: "valid until".
    public var dueDate: Date?
    public var items: [LineItem]
    public var discount: Discount
    public var taxes: [TaxLine]
    public var notes: String
    public var status: DocumentStatus
    public var currencyCode: String
    /// File names of job-site photos stored next to the library (not paths).
    public var photoFileNames: [String]
    public var sourceEstimateID: UUID?
    public var convertedInvoiceID: UUID?
    public var sentDate: Date?
    public var paidDate: Date?

    public init(id: UUID = UUID(), kind: DocumentKind, number: String, clientID: UUID? = nil, title: String = "",
                issueDate: Date, dueDate: Date? = nil, items: [LineItem] = [], discount: Discount = .none,
                taxes: [TaxLine] = [], notes: String = "", status: DocumentStatus = .draft, currencyCode: String,
                photoFileNames: [String] = [], sourceEstimateID: UUID? = nil, convertedInvoiceID: UUID? = nil,
                sentDate: Date? = nil, paidDate: Date? = nil) {
        self.id = id
        self.kind = kind
        self.number = number
        self.clientID = clientID
        self.title = title
        self.issueDate = issueDate
        self.dueDate = dueDate
        self.items = items
        self.discount = discount
        self.taxes = taxes
        self.notes = notes
        self.status = status
        self.currencyCode = currencyCode
        self.photoFileNames = photoFileNames
        self.sourceEstimateID = sourceEstimateID
        self.convertedInvoiceID = convertedInvoiceID
        self.sentDate = sentDate
        self.paidDate = paidDate
    }

    public var totals: DocumentTotals { DocumentTotals(document: self) }

    /// `overdue` when a sent invoice is past its due date (end of that day) and unpaid.
    public func effectiveStatus(asOf now: Date, calendar: Calendar = .current) -> DocumentStatus {
        guard kind == .invoice, status == .sent, let due = dueDate else { return status }
        let startOfDueNextDay = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: due)) ?? due
        return now >= startOfDueNextDay ? .overdue : .sent
    }

    /// Allowed manual transitions shown in the UI.
    public var availableStatuses: [DocumentStatus] {
        kind == .estimate ? [.draft, .sent, .accepted] : [.draft, .sent, .paid]
    }

    public mutating func setStatus(_ new: DocumentStatus, on date: Date) {
        guard availableStatuses.contains(new) else { return }
        status = new
        switch new {
        case .sent: if sentDate == nil { sentDate = date }; paidDate = nil
        case .paid: paidDate = date; if sentDate == nil { sentDate = date }
        case .draft: sentDate = nil; paidDate = nil
        case .accepted: if sentDate == nil { sentDate = date }
        case .overdue: break
        }
    }
}

public struct BusinessProfile: Codable, Equatable, Sendable {
    public var businessName: String
    public var ownerName: String
    public var phone: String
    public var email: String
    public var address: String
    public var website: String
    /// Contractor licence / VAT / ABN / GST number line printed under the header.
    public var registrationNumber: String
    public var paymentInstructions: String
    public var defaultNotes: String
    public var logoFileName: String?
    public var currencyCode: String
    public var paymentTermsDays: Int
    public var estimateValidDays: Int
    public var defaultTaxes: [TaxLine]
    public var trade: Trade

    public init(businessName: String = "", ownerName: String = "", phone: String = "", email: String = "",
                address: String = "", website: String = "", registrationNumber: String = "",
                paymentInstructions: String = "", defaultNotes: String = "", logoFileName: String? = nil,
                currencyCode: String = "USD", paymentTermsDays: Int = 14, estimateValidDays: Int = 30,
                defaultTaxes: [TaxLine] = [], trade: Trade = .handyman) {
        self.businessName = businessName
        self.ownerName = ownerName
        self.phone = phone
        self.email = email
        self.address = address
        self.website = website
        self.registrationNumber = registrationNumber
        self.paymentInstructions = paymentInstructions
        self.defaultNotes = defaultNotes
        self.logoFileName = logoFileName
        self.currencyCode = currencyCode
        self.paymentTermsDays = paymentTermsDays
        self.estimateValidDays = estimateValidDays
        self.defaultTaxes = defaultTaxes
        self.trade = trade
    }

    /// Sensible first-run defaults for the device region (currency + tax rows).
    public static func defaults(forRegion region: String?) -> BusinessProfile {
        let r = TaxRegion.forRegionCode(region)
        return BusinessProfile(currencyCode: r.currencyCode, defaultTaxes: r.defaultTaxes)
    }
}
