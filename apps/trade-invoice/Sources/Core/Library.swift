import Foundation

/// Everything the app stores, as one Codable value written atomically to a JSON file
/// (photos and the logo are separate image files referenced by name). No server, no account.
public struct Library: Codable, Equatable, Sendable {
    public static let currentVersion = 1

    public var version: Int
    public var profile: BusinessProfile
    public var clients: [Client]
    public var documents: [Document]
    public var counters: DocumentCounters
    /// Documents created on the free tier (see `FreeQuota`). Lives here so it survives with the data.
    public var freeDocumentsUsed: Int

    public init(profile: BusinessProfile = BusinessProfile(), clients: [Client] = [], documents: [Document] = [],
                counters: DocumentCounters = DocumentCounters(), freeDocumentsUsed: Int = 0) {
        self.version = Self.currentVersion
        self.profile = profile
        self.clients = clients
        self.documents = documents
        self.counters = counters
        self.freeDocumentsUsed = freeDocumentsUsed
    }

    public enum LibraryError: Error, Equatable {
        case quotaReached
        case notFound
        case notAnEstimate
        case notSigned
        case alreadyRevised
        case payment(PaymentError)
    }

    public var quota: FreeQuota { FreeQuota(used: freeDocumentsUsed) }

    public func client(_ id: UUID?) -> Client? {
        guard let id else { return nil }
        return clients.first { $0.id == id }
    }

    public func document(_ id: UUID) -> Document? { documents.first { $0.id == id } }

    // MARK: Clients

    public mutating func upsert(_ client: Client) {
        if let i = clients.firstIndex(where: { $0.id == client.id }) { clients[i] = client } else { clients.append(client) }
    }

    /// Deletes a client; their documents keep a snapshot-free reference (shown as "No client").
    public mutating func deleteClient(_ id: UUID) {
        clients.removeAll { $0.id == id }
        for i in documents.indices where documents[i].clientID == id { documents[i].clientID = nil }
    }

    // MARK: Documents

    /// Creates a blank estimate or invoice with profile defaults. Consumes one free document.
    public mutating func create(_ kind: DocumentKind, clientID: UUID? = nil, on date: Date, isPro: Bool,
                                calendar: Calendar = .current) throws -> Document {
        var q = quota
        guard q.recordCreation(isPro: isPro) else { throw LibraryError.quotaReached }
        freeDocumentsUsed = q.used
        let number = counters.take(kind, existing: Set(documents.map(\.number)))
        let days = kind == .invoice ? profile.paymentTermsDays : profile.estimateValidDays
        let due = calendar.date(byAdding: .day, value: max(0, days), to: calendar.startOfDay(for: date))
        let doc = Document(kind: kind, number: number, clientID: clientID, issueDate: date, dueDate: due,
                           taxes: profile.defaultTaxes.map { TaxLine(name: $0.name, ratePercent: $0.ratePercent, compound: $0.compound) },
                           notes: profile.defaultNotes, currencyCode: profile.currencyCode)
        documents.insert(doc, at: 0)
        return doc
    }

    /// One tap: copies an estimate's client, lines, discount, taxes, notes and photos into a new
    /// draft invoice due in `paymentTermsDays`, and marks the estimate accepted. Free (no quota).
    /// Converting again returns the invoice already made from that estimate.
    public mutating func convertToInvoice(estimateID: UUID, on date: Date, calendar: Calendar = .current) throws -> Document {
        guard let i = documents.firstIndex(where: { $0.id == estimateID }) else { throw LibraryError.notFound }
        let estimate = documents[i]
        guard estimate.kind == .estimate else { throw LibraryError.notAnEstimate }
        if let existingID = estimate.convertedInvoiceID, let existing = document(existingID) { return existing }
        let number = counters.take(.invoice, existing: Set(documents.map(\.number)))
        let due = calendar.date(byAdding: .day, value: max(0, profile.paymentTermsDays), to: calendar.startOfDay(for: date))
        let invoice = Document(kind: .invoice, number: number, clientID: estimate.clientID, title: estimate.title,
                               issueDate: date, dueDate: due,
                               items: estimate.items.map { LineItem(title: $0.title, detail: $0.detail, quantity: $0.quantity, unit: $0.unit, unitPrice: $0.unitPrice, taxable: $0.taxable) },
                               discount: estimate.discount,
                               taxes: estimate.taxes.map { TaxLine(name: $0.name, ratePercent: $0.ratePercent, compound: $0.compound) },
                               notes: estimate.notes, status: .draft, currencyCode: estimate.currencyCode,
                               photos: estimate.photos.map {
                                   JobPhoto(originalFileName: $0.originalFileName, markedUpFileName: $0.markedUpFileName,
                                            caption: $0.caption, marks: $0.marks)
                               },
                               payments: estimate.payments.map {
                                   PaymentRecord(date: $0.date, amount: $0.amount, method: $0.method, note: $0.note, isDeposit: $0.isDeposit)
                               },
                               sourceEstimateID: estimate.id)
        documents[i].convertedInvoiceID = invoice.id
        documents[i].setStatus(.accepted, on: date)
        documents.insert(invoice, at: 0)
        return invoice
    }

    public mutating func update(_ doc: Document) {
        guard let i = documents.firstIndex(where: { $0.id == doc.id }) else { return }
        let existing = documents[i]
        var safe = doc
        if existing.isAmountsLocked, amountsDiffer(existing, safe) {
            // Signed documents keep their line items, discount, taxes and currency.
            safe.items = existing.items
            safe.discount = existing.discount
            safe.taxes = existing.taxes
            safe.currencyCode = existing.currencyCode
        }
        documents[i] = safe
    }

    private func amountsDiffer(_ a: Document, _ b: Document) -> Bool {
        a.items != b.items || a.discount != b.discount || a.taxes != b.taxes || a.currencyCode != b.currencyCode
    }

    /// Records a deposit or partial payment. The document number and line/tax totals are unchanged.
    public mutating func addPayment(to id: UUID, _ payment: PaymentRecord) throws {
        guard let i = documents.firstIndex(where: { $0.id == id }) else { throw LibraryError.notFound }
        do {
            try documents[i].addPayment(payment)
        } catch let error as PaymentError {
            throw LibraryError.payment(error)
        }
    }

    public mutating func removePayment(_ paymentID: UUID, from id: UUID) throws {
        guard let i = documents.firstIndex(where: { $0.id == id }) else { throw LibraryError.notFound }
        documents[i].removePayment(paymentID)
    }

    public mutating func applySignature(to id: UUID, _ signature: DocumentSignature) throws {
        guard let i = documents.firstIndex(where: { $0.id == id }) else { throw LibraryError.notFound }
        documents[i].applySignature(signature)
    }

    /// Makes a new numbered revision of a signed document (`EST-0007` → `EST-0007-R2`).
    /// Copies lines, taxes, photos and payments, clears the signature, and does not consume
    /// a free-document slot or advance the main EST/INV counters.
    public mutating func revise(_ id: UUID, on date: Date) throws -> Document {
        guard let i = documents.firstIndex(where: { $0.id == id }) else { throw LibraryError.notFound }
        let original = documents[i]
        guard original.isAmountsLocked else { throw LibraryError.notSigned }
        if let existing = original.successorID, let found = document(existing) { return found }
        let nextRev = original.revisionNumber + 1
        var copy = original
        copy.id = UUID()
        copy.number = DocumentCounters.revision(of: original.number, nextRevision: nextRev)
        copy.revisionOf = original.id
        copy.revisionNumber = nextRev
        copy.successorID = nil
        copy.signature = nil
        copy.status = .draft
        copy.sentDate = nil
        copy.paidDate = nil
        copy.issueDate = date
        copy.convertedInvoiceID = nil
        copy.payments = original.payments.map {
            PaymentRecord(date: $0.date, amount: $0.amount, method: $0.method, note: $0.note, isDeposit: $0.isDeposit)
        }
        copy.photos = original.photos // same file names; images stay shared
        documents[i].successorID = copy.id
        documents.insert(copy, at: 0)
        return copy
    }

    /// Removes a document. Returns photo file names no other document references (safe to delete).
    @discardableResult
    public mutating func deleteDocument(_ id: UUID) -> [String] {
        guard let doc = document(id) else { return [] }
        documents.removeAll { $0.id == id }
        for i in documents.indices {
            if documents[i].convertedInvoiceID == id { documents[i].convertedInvoiceID = nil }
            if documents[i].sourceEstimateID == id { documents[i].sourceEstimateID = nil }
            if documents[i].successorID == id { documents[i].successorID = nil }
            if documents[i].revisionOf == id { documents[i].revisionOf = nil }
        }
        let stillUsed = Set(documents.flatMap(\.allFileNames))
        return doc.allFileNames.filter { !stillUsed.contains($0) }
    }

    // MARK: Summary

    /// Unpaid sent invoices, split into not-yet-due and overdue, per currency.
    public func outstanding(asOf now: Date, calendar: Calendar = .current) -> [String: (open: Decimal, overdue: Decimal)] {
        var result: [String: (open: Decimal, overdue: Decimal)] = [:]
        for d in documents where d.kind == .invoice {
            let s = d.effectiveStatus(asOf: now, calendar: calendar)
            guard s == .sent || s == .overdue || s == .partial else { continue }
            var entry = result[d.currencyCode] ?? (0, 0)
            if s == .overdue { entry.overdue += d.balanceDue } else { entry.open += d.balanceDue }
            result[d.currencyCode] = entry
        }
        return result
    }

    // MARK: Persistence

    public static func decode(_ data: Data) throws -> Library {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(Library.self, from: data)
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(self)
    }
}
