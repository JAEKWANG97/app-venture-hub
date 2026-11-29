import XCTest
import Foundation
@testable import InvoiceCore

final class SignatureRevisionTests: XCTestCase {
    private var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(secondsFromGMT: 0)!
        return c
    }()
    private let day0 = Date(timeIntervalSince1970: 1_796_000_000)

    func testRevisionNumbering() {
        XCTAssertEqual(DocumentCounters.baseNumber(of: "EST-0007"), "EST-0007")
        XCTAssertEqual(DocumentCounters.revision(of: "EST-0007", nextRevision: 2), "EST-0007-R2")
        XCTAssertEqual(DocumentCounters.revision(of: "EST-0007-R2", nextRevision: 3), "EST-0007-R3")
        XCTAssertEqual(DocumentCounters.revision(of: "INV-0006-R3", nextRevision: 4), "INV-0006-R4")
    }

    func testSigningLocksAmountsAndReviseMakesNewNumber() throws {
        var lib = Library()
        var doc = try lib.create(.estimate, on: day0, isPro: true, calendar: cal)
        doc.items = [LineItem(title: "Panel upgrade", unitPrice: 2_400)]
        doc.taxes = [TaxLine(name: "Tax", ratePercent: 8)]
        lib.update(doc)
        let used = lib.freeDocumentsUsed
        let nextEst = lib.counters.nextEstimate
        let total = lib.document(doc.id)!.totals.total
        try lib.applySignature(to: doc.id, DocumentSignature(imageFileName: "sig-1.png", printedName: "Alex Client", signedAt: day0))
        let signed = lib.document(doc.id)!
        XCTAssertTrue(signed.isAmountsLocked)
        XCTAssertEqual(signed.status, .accepted)
        XCTAssertEqual(signed.signature?.printedName, "Alex Client")

        var edited = signed
        edited.items = [LineItem(title: "Changed", unitPrice: 1)]
        edited.discount = .amount(50)
        edited.currencyCode = "EUR"
        lib.update(edited)
        let locked = lib.document(doc.id)!
        XCTAssertEqual(locked.items.first?.title, "Panel upgrade")
        XCTAssertEqual(locked.items.first?.unitPrice, 2_400)
        XCTAssertEqual(locked.discount, .none)
        XCTAssertEqual(locked.currencyCode, "USD")
        XCTAssertEqual(locked.totals.total, total)
        // Payments and notes can still be recorded on a signed document.
        try lib.addPayment(to: doc.id, PaymentRecord(date: day0, amount: 100, method: "Venmo", isDeposit: true))
        var noted = lib.document(doc.id)!
        noted.notes = "Signed on site"
        lib.update(noted)
        XCTAssertEqual(lib.document(doc.id)?.notes, "Signed on site")
        XCTAssertEqual(lib.document(doc.id)?.amountPaid, 100)

        let revision = try lib.revise(doc.id, on: day0.addingTimeInterval(60))
        XCTAssertEqual(revision.number, "EST-0001-R2")
        XCTAssertEqual(revision.revisionNumber, 2)
        XCTAssertEqual(revision.revisionOf, doc.id)
        XCTAssertNil(revision.signature)
        XCTAssertFalse(revision.isAmountsLocked)
        XCTAssertEqual(revision.status, .draft)
        XCTAssertEqual(revision.totals.total, total)
        XCTAssertEqual(revision.amountPaid, 100)
        XCTAssertEqual(revision.items.first?.title, "Panel upgrade")
        XCTAssertEqual(lib.document(doc.id)?.successorID, revision.id)
        XCTAssertEqual(lib.document(doc.id)?.number, "EST-0001")
        XCTAssertEqual(lib.counters.nextEstimate, nextEst)
        XCTAssertEqual(lib.freeDocumentsUsed, used)

        // Revising again on the original returns the existing successor.
        XCTAssertEqual(try lib.revise(doc.id, on: day0).id, revision.id)

        // Sign the revision and go to R3.
        try lib.applySignature(to: revision.id, DocumentSignature(imageFileName: "sig-2.png", printedName: "Alex Client", signedAt: day0))
        let r3 = try lib.revise(revision.id, on: day0)
        XCTAssertEqual(r3.number, "EST-0001-R3")
        XCTAssertEqual(r3.revisionNumber, 3)
        XCTAssertEqual(lib.counters.nextEstimate, nextEst)
        XCTAssertEqual(lib.freeDocumentsUsed, used)
    }

    func testCannotReviseUnsigned() throws {
        var lib = Library()
        let doc = try lib.create(.invoice, on: day0, isPro: true, calendar: cal)
        XCTAssertThrowsError(try lib.revise(doc.id, on: day0)) { error in
            XCTAssertEqual(error as? Library.LibraryError, .notSigned)
        }
    }

    func testDeleteDoesNotRemoveSharedSignatureOrPhotoOfRevision() throws {
        var lib = Library()
        var doc = try lib.create(.estimate, on: day0, isPro: true, calendar: cal)
        doc.photos = [JobPhoto(originalFileName: "job.jpg")]
        lib.update(doc)
        try lib.applySignature(to: doc.id, DocumentSignature(imageFileName: "sig.png", printedName: "Pat", signedAt: day0))
        let rev = try lib.revise(doc.id, on: day0)
        let removed = lib.deleteDocument(doc.id)
        XCTAssertFalse(removed.contains("job.jpg"))
        XCTAssertTrue(removed.contains("sig.png")) // only the original was signed
        XCTAssertEqual(lib.document(rev.id)?.photos.first?.originalFileName, "job.jpg")
    }
}
