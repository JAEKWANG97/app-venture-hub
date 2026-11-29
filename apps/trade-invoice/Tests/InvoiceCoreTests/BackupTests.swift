import XCTest
import Foundation
@testable import InvoiceCore

final class BackupTests: XCTestCase {
    private var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(secondsFromGMT: 0)!
        return c
    }()
    private let day0 = Date(timeIntervalSince1970: 1_796_000_000)

    private func sampleLibrary() throws -> (Library, [String: Data]) {
        var lib = Library(profile: BusinessProfile(businessName: "Ridge Plumbing", currencyCode: "USD",
                                                   paymentMethods: [SavedPaymentMethod(kind: .venmo, value: "ridge-plumb")]))
        let client = Client(name: "Johnson Residence", phone: "555-0100")
        lib.upsert(client)
        var doc = try lib.create(.invoice, clientID: client.id, on: day0, isPro: true, calendar: cal)
        doc.items = [LineItem(title: "Repair", unitPrice: 180)]
        doc.photos = [JobPhoto(originalFileName: "photo.jpg", caption: "Before")]
        lib.update(doc)
        try lib.addPayment(to: doc.id, PaymentRecord(date: day0, amount: 50, method: "Venmo", isDeposit: true))
        try lib.applySignature(to: doc.id, DocumentSignature(imageFileName: "sig.png", printedName: "A. Johnson", signedAt: day0))
        lib.freeDocumentsUsed = 1
        let files: [String: Data] = [
            "photo.jpg": Data("photo-bytes".utf8),
            "sig.png": Data("sig-bytes".utf8),
        ]
        return (lib, files)
    }

    func testZipRoundTripPreservesBytesAndUTF8Names() throws {
        let payload = Data((0..<4096).map { UInt8($0 % 251) })
        let packed = try ZipStore.pack([
            "library.json": Data("{\"ok\":true}".utf8),
            "Images/사진.png": payload,
            "empty.txt": Data(),
        ])
        let unpacked = try ZipStore.unpack(packed)
        XCTAssertEqual(unpacked["library.json"], Data("{\"ok\":true}".utf8))
        XCTAssertEqual(unpacked["Images/사진.png"], payload)
        XCTAssertEqual(unpacked["empty.txt"], Data())
        XCTAssertEqual(unpacked.count, 3)
    }

    func testBackupRoundTripRestoresLibraryPaymentsSignatureAndImages() throws {
        let (lib, files) = try sampleLibrary()
        let zip = try BackupArchive.pack(library: lib, files: files, createdAt: day0)
        let out = try BackupArchive.unpack(zip)
        XCTAssertEqual(out.library.profile.businessName, "Ridge Plumbing")
        XCTAssertEqual(out.library.profile.paymentMethods.first?.kind, .venmo)
        XCTAssertEqual(out.library.documents.count, 1)
        let doc = out.library.documents[0]
        XCTAssertEqual(doc.amountPaid, 50)
        XCTAssertEqual(doc.signature?.printedName, "A. Johnson")
        XCTAssertEqual(doc.photos.first?.caption, "Before")
        XCTAssertEqual(out.files["photo.jpg"], Data("photo-bytes".utf8))
        XCTAssertEqual(out.files["sig.png"], Data("sig-bytes".utf8))
        XCTAssertEqual(out.manifest?.documentCount, 1)
        XCTAssertEqual(out.manifest?.clientCount, 1)
        // Re-pack the unpacked result and compare libraries (stable encode).
        let again = try BackupArchive.pack(library: out.library, files: out.files, createdAt: day0)
        let out2 = try BackupArchive.unpack(again)
        XCTAssertEqual(out2.library, out.library)
        XCTAssertEqual(out2.files, out.files)
    }

    func testMergeKeepsExistingIDsAndTakesMaxCounters() throws {
        var existing = Library(profile: BusinessProfile(businessName: "Local Shop"))
        let existingClient = Client(name: "Keep Me")
        existing.upsert(existingClient)
        var keep = try existing.create(.estimate, clientID: existingClient.id, on: day0, isPro: true, calendar: cal)
        keep.items = [LineItem(title: "Local only", unitPrice: 10)]
        existing.update(keep)
        existing.counters.nextEstimate = 8
        existing.counters.nextInvoice = 3
        existing.freeDocumentsUsed = 2

        let (incoming, files) = try sampleLibrary()
        // Also include a colliding document id? incoming has its own ids; add a copy of keep's id
        // Merge should skip existing document/client ids and copy new ones.
        let applied = BackupArchive.apply(incoming: incoming, incomingFiles: files, onto: existing, mode: .merge)
        XCTAssertEqual(applied.library.profile.businessName, "Local Shop") // profile kept
        XCTAssertEqual(applied.library.profile.paymentMethods.first?.kind, .venmo) // filled in when empty
        XCTAssertEqual(applied.library.clients.count, 2)
        XCTAssertEqual(applied.library.documents.count, 2)
        XCTAssertEqual(applied.library.counters.nextEstimate, 8)
        XCTAssertEqual(applied.library.counters.nextInvoice, max(3, incoming.counters.nextInvoice))
        XCTAssertEqual(applied.library.freeDocumentsUsed, max(2, incoming.freeDocumentsUsed))
        XCTAssertEqual(applied.filesToWrite["photo.jpg"], Data("photo-bytes".utf8))
        XCTAssertEqual(applied.filesToWrite["sig.png"], Data("sig-bytes".utf8))
        XCTAssertTrue(applied.library.documents.contains { $0.id == keep.id })
        XCTAssertTrue(applied.library.documents.contains { $0.signature != nil })
    }

    func testMergeSkipsDuplicateDocumentIDs() throws {
        let (incoming, files) = try sampleLibrary()
        var existing = incoming
        existing.profile.businessName = "Already Here"
        existing.profile.paymentMethods = [SavedPaymentMethod(kind: .zelle, value: "555")]
        // incoming has a new client/document, but we'll only use the same library: merge should add nothing
        let applied = BackupArchive.apply(incoming: incoming, incomingFiles: files, onto: existing, mode: .merge)
        XCTAssertEqual(applied.library.documents.count, incoming.documents.count)
        XCTAssertEqual(applied.library.profile.businessName, "Already Here")
        XCTAssertEqual(applied.library.profile.paymentMethods.first?.kind, .zelle)
        XCTAssertTrue(applied.filesToWrite.isEmpty)
    }

    func testOverwriteReplacesAll() throws {
        var existing = Library(profile: BusinessProfile(businessName: "Old"))
        _ = try existing.create(.estimate, on: day0, isPro: true, calendar: cal)
        let (incoming, files) = try sampleLibrary()
        let applied = BackupArchive.apply(incoming: incoming, incomingFiles: files, onto: existing, mode: .overwrite)
        XCTAssertEqual(applied.library, incoming)
        XCTAssertEqual(applied.filesToWrite, files)
        XCTAssertEqual(applied.library.profile.businessName, "Ridge Plumbing")
    }

    func testUnpackRejectsMissingLibrary() throws {
        let zip = try ZipStore.pack(["manifest.json": Data("{}".utf8)])
        XCTAssertThrowsError(try BackupArchive.unpack(zip)) { error in
            XCTAssertEqual(error as? BackupError, .missingLibrary)
        }
        XCTAssertThrowsError(try BackupArchive.unpack(Data("not a zip".utf8))) { error in
            XCTAssertEqual(error as? BackupError, .invalidArchive)
        }
    }
}
