import XCTest
@testable import InvoiceCore

final class PersistenceAndExportTests: XCTestCase {
    func d(_ s: String) -> Decimal { Decimal(string: s, locale: Locale(identifier: "en_US_POSIX"))! }
    let day0 = Date(timeIntervalSince1970: 1_796_000_000)
    var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    func sampleLibrary() -> Library {
        var lib = Library(profile: BusinessProfile(businessName: "Rivera Plumbing", logoFileName: "logo.png", currencyCode: "USD",
                                                   defaultTaxes: [TaxLine(name: "Sales Tax", ratePercent: d("8.875"))], trade: .plumber))
        let client = Client(name: "Johnson, \"The\" Residence", email: "j@example.org")
        lib.upsert(client)
        var inv = try! lib.create(.invoice, clientID: client.id, on: day0, isPro: true, calendar: cal)
        inv.items = [LineItem(title: "Faucet replacement", detail: "Moen, chrome", quantity: d("1"), unitPrice: d("220")),
                     LineItem(title: "=HYPERLINK(\"x\")", quantity: d("2.5"), unit: "hr", unitPrice: d("110.10"), taxable: false)]
        inv.discount = .amount(d("0.10"))
        inv.setStatus(.sent, on: day0)
        lib.update(inv)
        return lib
    }

    func testRoundTripIsExact() throws {
        let lib = sampleLibrary()
        let data = try lib.encoded()
        let back = try Library.decode(data)
        XCTAssertEqual(back, lib)
        XCTAssertEqual(back.documents[0].taxes[0].ratePercent, d("8.875"))
        XCTAssertEqual(back.documents[0].items[1].unitPrice, d("110.10"))
        XCTAssertEqual(back.documents[0].discount, .amount(d("0.10")))
        // Decimals are stored as strings so no binary-float drift can sneak in.
        let json = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(json.contains("\"8.875\""), json)
    }

    func testDecodesLegacyNumericDecimals() throws {
        let json = #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","name":"VAT","ratePercent":20,"compound":false}"#
        let line = try JSONDecoder().decode(TaxLine.self, from: Data(json.utf8))
        XCTAssertEqual(line.ratePercent, 20)
    }

    func testAllDiscountKindsRoundTrip() throws {
        for disc in [Discount.none, .percent(d("12.5")), .amount(d("40"))] {
            let data = try JSONEncoder().encode(disc)
            XCTAssertEqual(try JSONDecoder().decode(Discount.self, from: data), disc)
        }
    }

    func testDocumentsCSV() {
        let csv = CSVExporter.documentsCSV(sampleLibrary(), asOf: day0, calendar: cal)
        let lines = csv.components(separatedBy: "\r\n")
        XCTAssertEqual(lines[0], CSVExporter.documentHeader.joined(separator: ","))
        // 220 + 275.25 = 495.25 − 0.10; tax on taxable share 220 − 0.04 = 219.96 × 8.875% = 19.52
        XCTAssertEqual(lines[1], "Invoice,INV-0001,sent,\"Johnson, \"\"The\"\" Residence\",,2026-11-30,2026-12-14,USD,495.25,0.10,19.52,514.67,2026-11-30,")
        XCTAssertTrue(csv.hasSuffix("\r\n"))
    }

    func testLineItemsCSVNeutralisesFormulas() {
        let csv = CSVExporter.lineItemsCSV(sampleLibrary())
        XCTAssertTrue(csv.contains("'=HYPERLINK"), csv)
        XCTAssertTrue(csv.contains(",2.5,hr,110.10,no,275.25,USD"), csv)
        XCTAssertTrue(csv.contains("Faucet replacement,\"Moen, chrome\",1,,220.00,yes,220.00,USD"), csv)
    }

    func testCSVFieldRules() {
        XCTAssertEqual(CSVExporter.field("plain"), "plain")
        XCTAssertEqual(CSVExporter.field("a,b"), "\"a,b\"")
        XCTAssertEqual(CSVExporter.field("line1\nline2"), "\"line1\nline2\"")
        XCTAssertEqual(CSVExporter.field("+cmd"), "'+cmd")
        XCTAssertEqual(CSVExporter.field("@SUM(A1)"), "'@SUM(A1)")
        XCTAssertEqual(CSVExporter.field("-12.50"), "-12.50")   // real negative numbers stay numbers
        XCTAssertEqual(CSVExporter.field(""), "")
    }

    func testPaginationKeepsRowsAndMovesTotalsWhenNeeded() {
        let rows = Array(repeating: 20.0, count: 50)
        let r = PDFPagination.pages(rowHeights: rows, firstPageSpace: 300, otherPageSpace: 600, totalsHeight: 120)
        XCTAssertEqual(r.pages.first, 0..<15)
        XCTAssertEqual(r.pages.map(\.count).reduce(0, +), 50)
        XCTAssertEqual(r.pages[1], 15..<45)
        XCTAssertEqual(r.pages.last, 45..<50)
        XCTAssertFalse(r.totalsOnNewPage)
        let full = PDFPagination.pages(rowHeights: Array(repeating: 20.0, count: 15), firstPageSpace: 300, otherPageSpace: 600, totalsHeight: 120)
        XCTAssertEqual(full.pages, [0..<15])
        XCTAssertTrue(full.totalsOnNewPage)
        let empty = PDFPagination.pages(rowHeights: [], firstPageSpace: 300, otherPageSpace: 600, totalsHeight: 120)
        XCTAssertEqual(empty.pages, [0..<0])
        let tall = PDFPagination.pages(rowHeights: [900], firstPageSpace: 300, otherPageSpace: 600, totalsHeight: 10)
        XCTAssertEqual(tall.pages, [0..<1])  // an over-tall row still gets placed, never loops
    }

    func testPaperSize() {
        XCTAssertEqual(PaperSize.forRegion("US"), .letter)
        XCTAssertEqual(PaperSize.forRegion("ca"), .letter)
        XCTAssertEqual(PaperSize.forRegion("GB"), .a4)
        XCTAssertEqual(PaperSize.forRegion("KR"), .a4)
        XCTAssertEqual(PaperSize.forRegion(nil), .a4)
        XCTAssertEqual(PaperSize.letter.points.width, 612)
    }

    func testFileNames() {
        XCTAssertEqual(DocumentFileName.make(number: "INV-0007", clientName: "Johnson Residence"), "INV-0007 Johnson Residence.pdf")
        XCTAssertEqual(DocumentFileName.make(number: "EST-0001", clientName: "A/B: \"C\""), "EST-0001 A-B- -C-.pdf")
        XCTAssertEqual(DocumentFileName.make(number: "INV-0001", clientName: "  "), "INV-0001.pdf")
        XCTAssertEqual(DocumentFileName.make(number: "", clientName: nil, ext: "csv"), "document.csv")
        XCTAssertEqual(DocumentFileName.make(number: "INV-0006", clientName: "Johnson Residence", signed: true), "INV-0006 Johnson Residence signed.pdf")
    }

    func testTradePresetsCoverFiveTrades() {
        XCTAssertEqual(Trade.allCases.count, 5)
        for trade in Trade.allCases {
            let items = TradePresets.items(for: trade)
            XCTAssertGreaterThanOrEqual(items.count, 6, trade.rawValue)
            XCTAssertEqual(Set(items.map(\.title)).count, items.count, "duplicate preset in \(trade)")
            XCTAssertFalse(trade.displayName.isEmpty)
        }
        let labor = TradePresets.items(for: .plumber)[0]
        XCTAssertFalse(labor.taxable)
        XCTAssertEqual(labor.makeLine(currencyCode: "USD").unitPrice, 110)
        XCTAssertEqual(labor.makeLine(currencyCode: "GBP").unitPrice, 0)
        XCTAssertEqual(labor.makeLine(currencyCode: "USD", localizedTitle: "인건비").title, "인건비")
    }

    func testTaxPresets() {
        XCTAssertEqual(TaxPresets.presets(for: .ca).first?.region, "CA")
        XCTAssertEqual(TaxPresets.presets(for: .gb).first?.ratePercent, 20)
        XCTAssertEqual(TaxPresets.all.count, TaxPresets.presets(for: .au).count)
        let qst = TaxPresets.all.first { $0.name == "QST" }!
        XCTAssertEqual(qst.ratePercent, d("9.975"))
        XCTAssertFalse(qst.compound)
        XCTAssertTrue(TaxPresets.all.contains { $0.label.contains("NS") && $0.ratePercent == 14 })
        XCTAssertFalse(TaxPresets.all.contains { $0.label.contains("%") })  // labels are localization keys
        XCTAssertEqual(TaxRegion.forRegionCode("uk"), .gb)
        XCTAssertEqual(TaxRegion.forRegionCode("FR"), .other)
    }
}
