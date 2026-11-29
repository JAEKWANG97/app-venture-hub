import XCTest
@testable import InvoiceCore

final class TotalsTests: XCTestCase {
    func d(_ s: String) -> Decimal { Decimal(string: s, locale: Locale(identifier: "en_US_POSIX"))! }
    func item(_ q: String, _ p: String, taxable: Bool = true) -> LineItem {
        LineItem(title: "x", quantity: d(q), unitPrice: d(p), taxable: taxable)
    }

    func testEmptyDocument() {
        let t = DocumentTotals(items: [], discount: .percent(10), taxes: [TaxLine(name: "VAT", ratePercent: 20)], currencyCode: "USD")
        XCTAssertEqual(t.subtotal, 0)
        XCTAssertEqual(t.discount, 0)
        XCTAssertEqual(t.taxTotal, 0)
        XCTAssertEqual(t.total, 0)
    }

    func testLineTotalsRoundEachLine() {
        // 3 × 33.333 = 99.999 → 100.00; 0.5 × 0.01 = 0.005 → 0.01
        let a = item("3", "33.333"), b = item("0.5", "0.01")
        let t = DocumentTotals(items: [a, b], discount: .none, taxes: [], currencyCode: "USD")
        XCTAssertEqual(t.lineTotal(a), d("100.00"))
        XCTAssertEqual(t.lineTotal(b), d("0.01"))
        XCTAssertEqual(t.subtotal, d("100.01"))
        XCTAssertEqual(t.total, d("100.01"))
    }

    func testUSSalesTaxSkipsLabor() {
        // NYC 8.875%: labour 3h × $110 not taxed, parts $220 taxed.
        let labor = item("3", "110", taxable: false), parts = item("1", "220")
        let t = DocumentTotals(items: [labor, parts], discount: .none,
                               taxes: [TaxLine(name: "Sales Tax", ratePercent: d("8.875"))], currencyCode: "USD")
        XCTAssertEqual(t.subtotal, d("550"))
        XCTAssertEqual(t.taxableSubtotal, d("220"))
        XCTAssertEqual(t.taxes[0].amount, d("19.53"))   // 19.525 → 19.53
        XCTAssertEqual(t.total, d("569.53"))
    }

    func testPercentDiscountSharedProportionallyWithTaxableLines() {
        // subtotal 400 (300 labour + 100 taxable), 10% off = 40 → taxable share 10 → base 90.
        let t = DocumentTotals(items: [item("1", "300", taxable: false), item("1", "100")], discount: .percent(10),
                               taxes: [TaxLine(name: "Sales Tax", ratePercent: 7)], currencyCode: "USD")
        XCTAssertEqual(t.discount, d("40"))
        XCTAssertEqual(t.taxableBase, d("90"))
        XCTAssertEqual(t.taxes[0].amount, d("6.30"))
        XCTAssertEqual(t.total, d("366.30"))
    }

    func testFixedDiscountIsCappedAtSubtotal() {
        let t = DocumentTotals(items: [item("1", "50")], discount: .amount(80),
                               taxes: [TaxLine(name: "VAT", ratePercent: 20)], currencyCode: "GBP")
        XCTAssertEqual(t.discount, d("50"))
        XCTAssertEqual(t.taxTotal, 0)
        XCTAssertEqual(t.total, 0)
    }

    func testNegativeAndOverHundredPercentDiscountsAreClamped() {
        let neg = DocumentTotals(items: [item("1", "100")], discount: .percent(-5), taxes: [], currencyCode: "USD")
        XCTAssertEqual(neg.total, 100)
        let big = DocumentTotals(items: [item("1", "100")], discount: .percent(150), taxes: [], currencyCode: "USD")
        XCTAssertEqual(big.total, 0)
        let negAmount = DocumentTotals(items: [item("1", "100")], discount: .amount(-20), taxes: [], currencyCode: "USD")
        XCTAssertEqual(negAmount.total, 100)
    }

    func testUKVAT20() {
        let t = DocumentTotals(items: [item("2", "45.50"), item("1", "120")], discount: .none,
                               taxes: [TaxLine(name: "VAT", ratePercent: 20)], currencyCode: "GBP")
        XCTAssertEqual(t.subtotal, d("211"))
        XCTAssertEqual(t.taxes[0].amount, d("42.20"))
        XCTAssertEqual(t.total, d("253.20"))
    }

    func testCanadaGSTPlusPSTAreBothOnTheBase() {
        // BC: GST 5% + PST 7%, neither compounds.
        let t = DocumentTotals(items: [item("1", "1000")], discount: .none,
                               taxes: [TaxLine(name: "GST", ratePercent: 5), TaxLine(name: "PST", ratePercent: 7)], currencyCode: "CAD")
        XCTAssertEqual(t.taxes.map(\.amount), [d("50"), d("70")])
        XCTAssertEqual(t.total, d("1120"))
    }

    func testQuebecQSTIsNotCompound() {
        let t = DocumentTotals(items: [item("1", "199.99")], discount: .none,
                               taxes: [TaxLine(name: "GST", ratePercent: 5), TaxLine(name: "QST", ratePercent: d("9.975"))], currencyCode: "CAD")
        XCTAssertEqual(t.taxes[0].amount, d("10.00"))   // 9.9995
        XCTAssertEqual(t.taxes[1].amount, d("19.95"))   // 19.949
        XCTAssertEqual(t.total, d("229.94"))
    }

    func testCompoundTaxIncludesTaxesAbove() {
        // Pre-2013 Québec style: QST 8.5% on (base + GST).
        let t = DocumentTotals(items: [item("1", "100")], discount: .none,
                               taxes: [TaxLine(name: "GST", ratePercent: 5), TaxLine(name: "QST", ratePercent: d("8.5"), compound: true)],
                               currencyCode: "CAD")
        XCTAssertEqual(t.taxes[1].base, d("105"))
        XCTAssertEqual(t.taxes[1].amount, d("8.93"))   // 8.925 → 8.93
        XCTAssertEqual(t.total, d("113.93"))
    }

    func testCompoundOrderMatters() {
        let compoundFirst = DocumentTotals(items: [item("1", "100")], discount: .none,
                                           taxes: [TaxLine(name: "A", ratePercent: 10, compound: true), TaxLine(name: "B", ratePercent: 10)],
                                           currencyCode: "USD")
        XCTAssertEqual(compoundFirst.taxes.map(\.amount), [d("10"), d("10")])  // nothing above A
        let compoundSecond = DocumentTotals(items: [item("1", "100")], discount: .none,
                                            taxes: [TaxLine(name: "A", ratePercent: 10), TaxLine(name: "B", ratePercent: 10, compound: true)],
                                            currencyCode: "USD")
        XCTAssertEqual(compoundSecond.taxes.map(\.amount), [d("10"), d("11")])
    }

    func testAustraliaGST() {
        let t = DocumentTotals(items: [item("4", "62.50")], discount: .amount(d("12.34")),
                               taxes: [TaxLine(name: "GST", ratePercent: 10)], currencyCode: "AUD")
        XCTAssertEqual(t.subtotal, d("250"))
        XCTAssertEqual(t.taxableBase, d("237.66"))
        XCTAssertEqual(t.taxes[0].amount, d("23.77"))   // 23.766
        XCTAssertEqual(t.total, d("261.43"))
    }

    func testKRWHasNoDecimals() {
        let t = DocumentTotals(items: [item("3", "33333.4")], discount: .percent(d("2.5")),
                               taxes: [TaxLine(name: "VAT", ratePercent: 10)], currencyCode: "KRW")
        XCTAssertEqual(t.subtotal, d("100000"))         // 100000.2 → 100000
        XCTAssertEqual(t.discount, d("2500"))
        XCTAssertEqual(t.taxes[0].amount, d("9750"))
        XCTAssertEqual(t.total, d("107250"))
    }

    func testAllNonTaxableMeansZeroTax() {
        let t = DocumentTotals(items: [item("2", "140", taxable: false)], discount: .percent(5),
                               taxes: [TaxLine(name: "Sales Tax", ratePercent: 6)], currencyCode: "USD")
        XCTAssertEqual(t.taxTotal, 0)
        XCTAssertEqual(t.total, d("266"))
    }

    func testTotalAlwaysEqualsPartsSum() {
        // Property check over many awkward values: total == subtotal − discount + Σ tax, all at 2 dp.
        var rng = SystemRandomNumberGenerator()
        for _ in 0..<300 {
            let items = (0..<Int.random(in: 1...6, using: &rng)).map { _ in
                LineItem(title: "x", quantity: Decimal(Int.random(in: 1...400, using: &rng)) / 4,
                         unitPrice: Decimal(Int.random(in: 0...99999, using: &rng)) / 100, taxable: Bool.random(using: &rng))
            }
            let disc: Discount = [.none, .percent(Decimal(Int.random(in: 0...300, using: &rng)) / 10), .amount(Decimal(Int.random(in: 0...5000, using: &rng)) / 100)].randomElement(using: &rng)!
            let taxes = [TaxLine(name: "A", ratePercent: Decimal(Int.random(in: 0...15000, using: &rng)) / 1000),
                         TaxLine(name: "B", ratePercent: Decimal(Int.random(in: 0...10000, using: &rng)) / 1000, compound: Bool.random(using: &rng))]
            let t = DocumentTotals(items: items, discount: disc, taxes: taxes, currencyCode: "USD")
            XCTAssertEqual(t.total, t.subtotal - t.discount + t.taxTotal)
            XCTAssertEqual(t.total, Money.round(t.total, scale: 2))
            XCTAssertGreaterThanOrEqual(t.total, 0)
            XCTAssertLessThanOrEqual(t.discount, t.subtotal)
            XCTAssertLessThanOrEqual(t.taxableBase, t.taxableSubtotal)
        }
    }

    func testDocumentTotalsUsesDocumentCurrency() {
        let doc = Document(kind: .invoice, number: "INV-0001", issueDate: Date(timeIntervalSince1970: 0),
                           items: [item("1", "10.5")], currencyCode: "JPY")
        XCTAssertEqual(doc.totals.total, d("11"))
    }
}
