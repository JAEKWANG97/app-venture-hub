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
    case partial    // derived or stored: some (not all) of the total has been received
    case paid       // invoices only (also derived when payments cover the total)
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
    /// Job-site photos (original + optional markup, caption). Files live next to the library.
    public var photos: [JobPhoto]
    public var payments: [PaymentRecord]
    public var signature: DocumentSignature?
    public var revisionOf: UUID?
    public var revisionNumber: Int
    public var successorID: UUID?
    public var sourceEstimateID: UUID?
    public var convertedInvoiceID: UUID?
    public var sentDate: Date?
    public var paidDate: Date?

    public init(id: UUID = UUID(), kind: DocumentKind, number: String, clientID: UUID? = nil, title: String = "",
                issueDate: Date, dueDate: Date? = nil, items: [LineItem] = [], discount: Discount = .none,
                taxes: [TaxLine] = [], notes: String = "", status: DocumentStatus = .draft, currencyCode: String,
                photos: [JobPhoto] = [], payments: [PaymentRecord] = [], signature: DocumentSignature? = nil,
                revisionOf: UUID? = nil, revisionNumber: Int = 1, successorID: UUID? = nil,
                sourceEstimateID: UUID? = nil, convertedInvoiceID: UUID? = nil,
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
        self.photos = photos
        self.payments = payments
        self.signature = signature
        self.revisionOf = revisionOf
        self.revisionNumber = revisionNumber
        self.successorID = successorID
        self.sourceEstimateID = sourceEstimateID
        self.convertedInvoiceID = convertedInvoiceID
        self.sentDate = sentDate
        self.paidDate = paidDate
    }

    public var totals: DocumentTotals { DocumentTotals(document: self) }

    public var paymentSummary: PaymentSummary {
        PaymentSummary(total: totals.total, payments: payments, currencyCode: currencyCode)
    }

    public var amountPaid: Decimal { paymentSummary.amountPaid }
    public var balanceDue: Decimal { paymentSummary.balanceDue }

    /// A signed document's line items, discount, taxes and currency cannot be edited in place.
    public var isAmountsLocked: Bool { signature != nil }

    /// Every image file this document references (photos, markups and the signature).
    public var allFileNames: [String] {
        photos.flatMap(\.fileNames) + [signature?.imageFileName].compactMap { $0 }
    }

    /// Backwards-compatible alias used by older call sites.
    public var allPhotoFileNames: [String] { allFileNames }

    /// `paid` when recorded payments cover the total; `partial` when some (not all) has been
    /// received; `overdue` when a sent/partial invoice is past its due date and still has a balance.
    /// Payments never change the document number or the line/tax totals.
    public func effectiveStatus(asOf now: Date, calendar: Calendar = .current) -> DocumentStatus {
        let summary = paymentSummary
        if summary.total > 0, summary.amountPaid >= summary.total { return .paid }
        // Manually marked paid (no payment rows) stays paid, even past the due date.
        if status == .paid, summary.amountPaid == 0 { return .paid }
        let hasBalance = summary.balanceDue > 0
        let pastDue: Bool = {
            guard kind == .invoice, let due = dueDate else { return false }
            let startOfDueNextDay = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: due)) ?? due
            return now >= startOfDueNextDay
        }()
        let wasSent = status == .sent || status == .partial || status == .overdue || sentDate != nil
        // Still overdue with a $0 total (empty invoice) so a sent past-due invoice is never "paid by default".
        if kind == .invoice, wasSent, pastDue { return .overdue }
        if summary.amountPaid > 0, hasBalance { return .partial }
        if status == .partial || status == .overdue { return .sent }
        return status
    }

    /// Allowed manual transitions shown in the UI. Partial is derived from payments, not picked.
    public var availableStatuses: [DocumentStatus] {
        kind == .estimate ? [.draft, .sent, .accepted] : [.draft, .sent, .paid]
    }

    public mutating func setStatus(_ new: DocumentStatus, on date: Date) {
        guard availableStatuses.contains(new) else { return }
        status = new
        switch new {
        case .sent: if sentDate == nil { sentDate = date }; if !(paymentSummary.total > 0 && amountPaid >= paymentSummary.total) { paidDate = nil }
        case .paid: paidDate = date; if sentDate == nil { sentDate = date }
        case .draft: sentDate = nil; paidDate = nil
        case .accepted: if sentDate == nil { sentDate = date }
        case .partial, .overdue: break
        }
    }

    /// Appends a deposit or payment. Rejects a non-positive amount and anything that would
    /// make the sum of payments exceed the document total. The line-item total is unchanged.
    @discardableResult
    public mutating func addPayment(_ payment: PaymentRecord) throws -> PaymentRecord {
        var rec = payment
        rec.amount = Money.round(rec.amount, currencyCode: currencyCode)
        if let error = paymentSummary.validate(rec.amount) { throw error }
        payments.append(rec)
        applyPaymentStatus(on: rec.date)
        return rec
    }

    public mutating func removePayment(_ id: UUID) {
        payments.removeAll { $0.id == id }
        applyPaymentStatus(on: Date())
    }

    public mutating func applySignature(_ signature: DocumentSignature) {
        self.signature = signature
        if kind == .estimate, status == .draft || status == .sent {
            setStatus(.accepted, on: signature.signedAt)
        }
    }

    private mutating func applyPaymentStatus(on date: Date) {
        let summary = paymentSummary
        if summary.total > 0, summary.amountPaid >= summary.total {
            status = .paid
            paidDate = date
            if sentDate == nil { sentDate = date }
        } else if status == .paid {
            paidDate = nil
            status = kind == .invoice ? (sentDate == nil ? .draft : .sent) : (sentDate == nil ? .draft : .accepted)
        }
    }

    private enum CodingKeys: String, CodingKey {
        case id, kind, number, clientID, title, issueDate, dueDate, items, discount, taxes, notes, status, currencyCode
        case photos, photoFileNames, payments, signature, revisionOf, revisionNumber, successorID, sourceEstimateID, convertedInvoiceID, sentDate, paidDate
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        kind = try c.decode(DocumentKind.self, forKey: .kind)
        number = try c.decode(String.self, forKey: .number)
        clientID = try c.decodeIfPresent(UUID.self, forKey: .clientID)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        issueDate = try c.decode(Date.self, forKey: .issueDate)
        dueDate = try c.decodeIfPresent(Date.self, forKey: .dueDate)
        items = try c.decodeIfPresent([LineItem].self, forKey: .items) ?? []
        discount = try c.decodeIfPresent(Discount.self, forKey: .discount) ?? .none
        taxes = try c.decodeIfPresent([TaxLine].self, forKey: .taxes) ?? []
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        status = try c.decodeIfPresent(DocumentStatus.self, forKey: .status) ?? .draft
        currencyCode = try c.decode(String.self, forKey: .currencyCode)
        if let list = try c.decodeIfPresent([JobPhoto].self, forKey: .photos) {
            photos = list
        } else if let names = try c.decodeIfPresent([String].self, forKey: .photoFileNames) {
            photos = names.map { JobPhoto(originalFileName: $0) }
        } else {
            photos = []
        }
        payments = try c.decodeIfPresent([PaymentRecord].self, forKey: .payments) ?? []
        signature = try c.decodeIfPresent(DocumentSignature.self, forKey: .signature)
        revisionOf = try c.decodeIfPresent(UUID.self, forKey: .revisionOf)
        revisionNumber = try c.decodeIfPresent(Int.self, forKey: .revisionNumber) ?? 1
        successorID = try c.decodeIfPresent(UUID.self, forKey: .successorID)
        sourceEstimateID = try c.decodeIfPresent(UUID.self, forKey: .sourceEstimateID)
        convertedInvoiceID = try c.decodeIfPresent(UUID.self, forKey: .convertedInvoiceID)
        sentDate = try c.decodeIfPresent(Date.self, forKey: .sentDate)
        paidDate = try c.decodeIfPresent(Date.self, forKey: .paidDate)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(kind, forKey: .kind)
        try c.encode(number, forKey: .number)
        try c.encodeIfPresent(clientID, forKey: .clientID)
        try c.encode(title, forKey: .title)
        try c.encode(issueDate, forKey: .issueDate)
        try c.encodeIfPresent(dueDate, forKey: .dueDate)
        try c.encode(items, forKey: .items)
        try c.encode(discount, forKey: .discount)
        try c.encode(taxes, forKey: .taxes)
        try c.encode(notes, forKey: .notes)
        try c.encode(status, forKey: .status)
        try c.encode(currencyCode, forKey: .currencyCode)
        try c.encode(photos, forKey: .photos)
        try c.encode(payments, forKey: .payments)
        try c.encodeIfPresent(signature, forKey: .signature)
        try c.encodeIfPresent(revisionOf, forKey: .revisionOf)
        try c.encode(revisionNumber, forKey: .revisionNumber)
        try c.encodeIfPresent(successorID, forKey: .successorID)
        try c.encodeIfPresent(sourceEstimateID, forKey: .sourceEstimateID)
        try c.encodeIfPresent(convertedInvoiceID, forKey: .convertedInvoiceID)
        try c.encodeIfPresent(sentDate, forKey: .sentDate)
        try c.encodeIfPresent(paidDate, forKey: .paidDate)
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
    public var paymentMethods: [SavedPaymentMethod]

    public init(businessName: String = "", ownerName: String = "", phone: String = "", email: String = "",
                address: String = "", website: String = "", registrationNumber: String = "",
                paymentInstructions: String = "", defaultNotes: String = "", logoFileName: String? = nil,
                currencyCode: String = "USD", paymentTermsDays: Int = 14, estimateValidDays: Int = 30,
                defaultTaxes: [TaxLine] = [], trade: Trade = .handyman,
                paymentMethods: [SavedPaymentMethod] = []) {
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
        self.paymentMethods = paymentMethods
    }

    enum CodingKeys: String, CodingKey {
        case businessName, ownerName, phone, email, address, website, registrationNumber
        case paymentInstructions, defaultNotes, logoFileName, currencyCode, paymentTermsDays
        case estimateValidDays, defaultTaxes, trade, paymentMethods
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        businessName = try c.decodeIfPresent(String.self, forKey: .businessName) ?? ""
        ownerName = try c.decodeIfPresent(String.self, forKey: .ownerName) ?? ""
        phone = try c.decodeIfPresent(String.self, forKey: .phone) ?? ""
        email = try c.decodeIfPresent(String.self, forKey: .email) ?? ""
        address = try c.decodeIfPresent(String.self, forKey: .address) ?? ""
        website = try c.decodeIfPresent(String.self, forKey: .website) ?? ""
        registrationNumber = try c.decodeIfPresent(String.self, forKey: .registrationNumber) ?? ""
        paymentInstructions = try c.decodeIfPresent(String.self, forKey: .paymentInstructions) ?? ""
        defaultNotes = try c.decodeIfPresent(String.self, forKey: .defaultNotes) ?? ""
        logoFileName = try c.decodeIfPresent(String.self, forKey: .logoFileName)
        currencyCode = try c.decodeIfPresent(String.self, forKey: .currencyCode) ?? "USD"
        paymentTermsDays = try c.decodeIfPresent(Int.self, forKey: .paymentTermsDays) ?? 14
        estimateValidDays = try c.decodeIfPresent(Int.self, forKey: .estimateValidDays) ?? 30
        defaultTaxes = try c.decodeIfPresent([TaxLine].self, forKey: .defaultTaxes) ?? []
        trade = try c.decodeIfPresent(Trade.self, forKey: .trade) ?? .handyman
        paymentMethods = try c.decodeIfPresent([SavedPaymentMethod].self, forKey: .paymentMethods) ?? []
    }

    /// Sensible first-run defaults for the device region (currency + tax rows).
    public static func defaults(forRegion region: String?) -> BusinessProfile {
        let r = TaxRegion.forRegionCode(region)
        return BusinessProfile(currencyCode: r.currencyCode, defaultTaxes: r.defaultTaxes)
    }
}
