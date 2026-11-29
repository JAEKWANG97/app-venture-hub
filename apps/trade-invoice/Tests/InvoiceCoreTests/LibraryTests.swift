import XCTest
@testable import InvoiceCore

final class LibraryTests: XCTestCase {
    var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Chicago")!
        return c
    }()
    let day0 = Date(timeIntervalSince1970: 1_796_000_000) // fixed date

    func testNumberingIsSequentialPerKind() {
        var c = DocumentCounters()
        XCTAssertEqual(c.take(.estimate), "EST-0001")
        XCTAssertEqual(c.take(.estimate), "EST-0002")
        XCTAssertEqual(c.take(.invoice), "INV-0001")
        XCTAssertEqual(DocumentCounters.format(.invoice, 12345), "INV-12345")
    }

    func testNumberingSkipsUsedNumbers() {
        var c = DocumentCounters(nextEstimate: 1, nextInvoice: 3)
        XCTAssertEqual(c.take(.invoice, existing: ["INV-0003", "INV-0004"]), "INV-0005")
        XCTAssertEqual(c.nextInvoice, 6)
    }

    func testFreeQuotaAllowsFiveDocuments() {
        var lib = Library()
        for i in 0..<5 {
            XCTAssertNoThrow(try lib.create(i % 2 == 0 ? .estimate : .invoice, on: day0, isPro: false, calendar: cal))
        }
        XCTAssertEqual(lib.quota.remaining, 0)
        XCTAssertThrowsError(try lib.create(.invoice, on: day0, isPro: false, calendar: cal)) {
            XCTAssertEqual($0 as? Library.LibraryError, .quotaReached)
        }
        XCTAssertEqual(lib.documents.count, 5)
        XCTAssertNoThrow(try lib.create(.invoice, on: day0, isPro: true, calendar: cal))
        XCTAssertEqual(lib.documents.count, 6)
    }

    func testDeletingDoesNotRefundQuota() {
        var lib = Library()
        let doc = try! lib.create(.estimate, on: day0, isPro: false, calendar: cal)
        lib.deleteDocument(doc.id)
        XCTAssertEqual(lib.quota.used, 1)
        XCTAssertEqual(lib.quota.remaining, 4)
    }

    func testFreeQuotaStruct() {
        var q = FreeQuota(used: 4)
        XCTAssertTrue(q.canCreate(isPro: false))
        XCTAssertTrue(q.recordCreation(isPro: false))
        XCTAssertFalse(q.recordCreation(isPro: false))
        XCTAssertEqual(q.used, 5)
        XCTAssertTrue(q.recordCreation(isPro: true))
        XCTAssertEqual(q.used, 5)
        XCTAssertEqual(FreeQuota(used: -3).remaining, 5)
    }

    func testCreateAppliesProfileDefaults() {
        var lib = Library(profile: BusinessProfile(defaultNotes: "Thanks!", currencyCode: "GBP", paymentTermsDays: 30,
                                                   estimateValidDays: 10, defaultTaxes: [TaxLine(name: "VAT", ratePercent: 20)]))
        let inv = try! lib.create(.invoice, on: day0, isPro: false, calendar: cal)
        XCTAssertEqual(inv.currencyCode, "GBP")
        XCTAssertEqual(inv.taxes.map(\.name), ["VAT"])
        XCTAssertEqual(inv.notes, "Thanks!")
        XCTAssertEqual(cal.dateComponents([.day], from: cal.startOfDay(for: day0), to: inv.dueDate!).day, 30)
        let est = try! lib.create(.estimate, on: day0, isPro: false, calendar: cal)
        XCTAssertEqual(cal.dateComponents([.day], from: cal.startOfDay(for: day0), to: est.dueDate!).day, 10)
        XCTAssertNotEqual(inv.taxes[0].id, lib.profile.defaultTaxes[0].id)
        XCTAssertEqual(lib.documents.first?.id, est.id) // newest first
    }

    func testConvertEstimateToInvoiceInOneStep() throws {
        var lib = Library(profile: BusinessProfile(paymentTermsDays: 14))
        let client = Client(name: "Johnson Residence")
        lib.upsert(client)
        var est = try lib.create(.estimate, clientID: client.id, on: day0, isPro: false, calendar: cal)
        est.title = "Kitchen faucet"
        est.items = [LineItem(title: "Faucet replacement", quantity: 1, unitPrice: 220),
                     LineItem(title: "Labor", quantity: 2, unit: "hr", unitPrice: 110, taxable: false)]
        est.discount = .percent(5)
        est.taxes = [TaxLine(name: "Sales Tax", ratePercent: 8)]
        est.photos = [JobPhoto(originalFileName: "a.jpg")]
        lib.update(est)
        let later = day0.addingTimeInterval(3 * 86_400)
        let inv = try lib.convertToInvoice(estimateID: est.id, on: later, calendar: cal)
        XCTAssertEqual(inv.kind, .invoice)
        XCTAssertEqual(inv.number, "INV-0001")
        XCTAssertEqual(inv.clientID, client.id)
        XCTAssertEqual(inv.title, "Kitchen faucet")
        XCTAssertEqual(inv.items.map(\.title), est.items.map(\.title))
        XCTAssertNotEqual(inv.items[0].id, est.items[0].id)
        XCTAssertEqual(inv.totals.total, est.totals.total)
        XCTAssertEqual(inv.photos.map(\.originalFileName), ["a.jpg"])
        XCTAssertEqual(inv.status, .draft)
        XCTAssertEqual(inv.sourceEstimateID, est.id)
        XCTAssertEqual(cal.dateComponents([.day], from: cal.startOfDay(for: later), to: inv.dueDate!).day, 14)
        let updatedEstimate = lib.document(est.id)!
        XCTAssertEqual(updatedEstimate.status, .accepted)
        XCTAssertEqual(updatedEstimate.convertedInvoiceID, inv.id)
        // Conversion is free and idempotent.
        XCTAssertEqual(lib.quota.used, 1)
        let again = try lib.convertToInvoice(estimateID: est.id, on: later, calendar: cal)
        XCTAssertEqual(again.id, inv.id)
        XCTAssertEqual(lib.documents.count, 2)
    }

    func testConvertWorksEvenWhenQuotaIsUsedUp() throws {
        var lib = Library(freeDocumentsUsed: 4)
        let est = try lib.create(.estimate, on: day0, isPro: false, calendar: cal)
        XCTAssertEqual(lib.quota.remaining, 0)
        XCTAssertNoThrow(try lib.convertToInvoice(estimateID: est.id, on: day0, calendar: cal))
    }

    func testConvertRejectsInvoicesAndUnknownIDs() throws {
        var lib = Library()
        let inv = try lib.create(.invoice, on: day0, isPro: false, calendar: cal)
        XCTAssertThrowsError(try lib.convertToInvoice(estimateID: inv.id, on: day0, calendar: cal)) {
            XCTAssertEqual($0 as? Library.LibraryError, .notAnEstimate)
        }
        XCTAssertThrowsError(try lib.convertToInvoice(estimateID: UUID(), on: day0, calendar: cal)) {
            XCTAssertEqual($0 as? Library.LibraryError, .notFound)
        }
    }

    func testDeleteReturnsOnlyUnsharedPhotos() throws {
        var lib = Library()
        var est = try lib.create(.estimate, on: day0, isPro: true, calendar: cal)
        est.photos = [JobPhoto(originalFileName: "shared.jpg"), JobPhoto(originalFileName: "own.jpg")]
        lib.update(est)
        let inv = try lib.convertToInvoice(estimateID: est.id, on: day0, calendar: cal)
        var invEdited = inv
        invEdited.photos = [JobPhoto(originalFileName: "shared.jpg")]
        lib.update(invEdited)
        XCTAssertEqual(lib.deleteDocument(est.id), ["own.jpg"])
        XCTAssertNil(lib.document(inv.id)?.sourceEstimateID)
        XCTAssertEqual(lib.deleteDocument(inv.id), ["shared.jpg"])
        XCTAssertEqual(lib.deleteDocument(UUID()), [])
    }

    func testDeleteClientDetachesDocuments() throws {
        var lib = Library()
        let c = Client(name: "A")
        lib.upsert(c)
        let doc = try lib.create(.invoice, clientID: c.id, on: day0, isPro: true, calendar: cal)
        lib.deleteClient(c.id)
        XCTAssertNil(lib.document(doc.id)?.clientID)
        XCTAssertTrue(lib.clients.isEmpty)
        var renamed = c
        renamed.name = "B"
        lib.upsert(renamed); lib.upsert(renamed)
        XCTAssertEqual(lib.clients.count, 1)
    }

    func testOverdueIsDerivedFromDueDate() {
        var doc = Document(kind: .invoice, number: "INV-0001", issueDate: day0, dueDate: day0, currencyCode: "USD")
        XCTAssertEqual(doc.effectiveStatus(asOf: day0.addingTimeInterval(86_400 * 5), calendar: cal), .draft)
        doc.setStatus(.sent, on: day0)
        let endOfDueDay = cal.date(byAdding: .second, value: 86_399, to: cal.startOfDay(for: day0))!
        XCTAssertEqual(doc.effectiveStatus(asOf: endOfDueDay, calendar: cal), .sent)
        XCTAssertEqual(doc.effectiveStatus(asOf: endOfDueDay.addingTimeInterval(1), calendar: cal), .overdue)
        doc.setStatus(.paid, on: day0)
        XCTAssertEqual(doc.effectiveStatus(asOf: day0.addingTimeInterval(86_400 * 50), calendar: cal), .paid)
        XCTAssertNotNil(doc.paidDate)
    }

    func testEstimatesNeverBecomeOverdueAndCannotBePaid() {
        var est = Document(kind: .estimate, number: "EST-0001", issueDate: day0, dueDate: day0, currencyCode: "USD")
        est.setStatus(.sent, on: day0)
        XCTAssertEqual(est.effectiveStatus(asOf: day0.addingTimeInterval(86_400 * 90), calendar: cal), .sent)
        est.setStatus(.paid, on: day0)
        XCTAssertEqual(est.status, .sent)
        XCTAssertEqual(est.availableStatuses, [.draft, .sent, .accepted])
    }

    func testStatusDatesFollowTransitions() {
        var doc = Document(kind: .invoice, number: "INV-0001", issueDate: day0, currencyCode: "USD")
        doc.setStatus(.paid, on: day0)
        XCTAssertEqual(doc.sentDate, day0)
        XCTAssertEqual(doc.paidDate, day0)
        doc.setStatus(.sent, on: day0.addingTimeInterval(10))
        XCTAssertNil(doc.paidDate)
        XCTAssertEqual(doc.sentDate, day0)
        doc.setStatus(.draft, on: day0)
        XCTAssertNil(doc.sentDate)
        doc.setStatus(.overdue, on: day0)
        XCTAssertEqual(doc.status, .draft)
    }

    func testOutstandingSplitsOpenAndOverduePerCurrency() throws {
        var lib = Library()
        var a = try lib.create(.invoice, on: day0, isPro: true, calendar: cal)
        a.items = [LineItem(title: "x", unitPrice: 100)]
        a.dueDate = day0
        a.setStatus(.sent, on: day0)
        var b = try lib.create(.invoice, on: day0, isPro: true, calendar: cal)
        b.items = [LineItem(title: "y", unitPrice: 50)]
        b.dueDate = day0.addingTimeInterval(86_400 * 30)
        b.setStatus(.sent, on: day0)
        var c = try lib.create(.invoice, on: day0, isPro: true, calendar: cal)
        c.items = [LineItem(title: "z", unitPrice: 999)]
        c.setStatus(.paid, on: day0)
        [a, b, c].forEach { lib.update($0) }
        let o = lib.outstanding(asOf: day0.addingTimeInterval(86_400 * 3), calendar: cal)
        XCTAssertEqual(o["USD"]?.overdue, 100)
        XCTAssertEqual(o["USD"]?.open, 50)
    }

    func testRegionDefaults() {
        XCTAssertEqual(BusinessProfile.defaults(forRegion: "US").currencyCode, "USD")
        XCTAssertEqual(BusinessProfile.defaults(forRegion: "GB").defaultTaxes.first?.ratePercent, 20)
        XCTAssertEqual(BusinessProfile.defaults(forRegion: "CA").defaultTaxes.first?.name, "GST")
        XCTAssertEqual(BusinessProfile.defaults(forRegion: "AU").currencyCode, "AUD")
        XCTAssertEqual(BusinessProfile.defaults(forRegion: "KR").currencyCode, "KRW")
        XCTAssertEqual(BusinessProfile.defaults(forRegion: nil).defaultTaxes, [])
    }
}
