import XCTest
import Foundation
@testable import InvoiceCore

final class PaymentTests: XCTestCase {
    private var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(secondsFromGMT: 0)!
        return c
    }()
    private let day0 = Date(timeIntervalSince1970: 1_796_000_000) // 2026-11-30 UTC

    private func invoice(total: Decimal, currency: String = "USD") -> Document {
        var doc = Document(kind: .invoice, number: "INV-0001", issueDate: day0, dueDate: day0.addingTimeInterval(86_400 * 14), currencyCode: currency)
        doc.items = [LineItem(title: "Labor", unitPrice: total)]
        return doc
    }

    func testPayURLs() {
        XCTAssertEqual(SavedPaymentMethod.payURL(kind: .venmo, value: "@jane-trades")?.absoluteString, "https://venmo.com/u/jane-trades")
        XCTAssertEqual(SavedPaymentMethod.payURL(kind: .venmo, value: "https://venmo.com/u/jane")?.absoluteString, "https://venmo.com/u/jane")
        XCTAssertEqual(SavedPaymentMethod.payURL(kind: .paypal, value: "jane.biz")?.absoluteString, "https://paypal.me/jane.biz")
        XCTAssertEqual(SavedPaymentMethod.payURL(kind: .paypal, value: "https://paypal.me/jane")?.absoluteString, "https://paypal.me/jane")
        XCTAssertEqual(SavedPaymentMethod.payURL(kind: .cashApp, value: "$Jane")?.absoluteString, "https://cash.app/$Jane")
        XCTAssertEqual(SavedPaymentMethod.payURL(kind: .cashApp, value: "Jane")?.absoluteString, "https://cash.app/$Jane")
        XCTAssertNil(SavedPaymentMethod.payURL(kind: .zelle, value: "555-0100"))
        XCTAssertEqual(SavedPaymentMethod.payURL(kind: .stripe, value: "https://buy.stripe.com/xyz")?.absoluteString, "https://buy.stripe.com/xyz")
        XCTAssertNil(SavedPaymentMethod.payURL(kind: .stripe, value: "not-a-url"))
        XCTAssertNil(SavedPaymentMethod.payURL(kind: .venmo, value: "  "))
        XCTAssertTrue(PaymentKind.venmo.printsQRCode)
        XCTAssertTrue(PaymentKind.paypal.printsQRCode)
        XCTAssertTrue(PaymentKind.cashApp.printsQRCode)
        XCTAssertFalse(PaymentKind.zelle.printsQRCode)
        XCTAssertFalse(PaymentKind.stripe.printsQRCode)
    }

    func testSumOfPaymentsCannotExceedTotal() throws {
        var doc = invoice(total: 100)
        let before = doc
        try doc.addPayment(PaymentRecord(date: day0, amount: 40, method: "Venmo", isDeposit: true))
        XCTAssertEqual(doc.amountPaid, 40)
        XCTAssertEqual(doc.balanceDue, 60)
        XCTAssertEqual(doc.totals.total, 100)
        XCTAssertEqual(doc.number, "INV-0001")
        XCTAssertThrowsError(try doc.addPayment(PaymentRecord(date: day0, amount: 70, method: "Cash"))) { error in
            XCTAssertEqual(error as? PaymentError, .exceedsBalance)
        }
        XCTAssertEqual(doc.payments.count, 1)
        XCTAssertEqual(doc.amountPaid, 40)
        XCTAssertEqual(doc.totals.total, before.totals.total)
        XCTAssertEqual(doc.number, before.number)
        XCTAssertThrowsError(try doc.addPayment(PaymentRecord(date: day0, amount: 0, method: "Cash"))) { error in
            XCTAssertEqual(error as? PaymentError, .notPositive)
        }
        XCTAssertThrowsError(try doc.addPayment(PaymentRecord(date: day0, amount: -5, method: "Cash"))) { error in
            XCTAssertEqual(error as? PaymentError, .notPositive)
        }
        try doc.addPayment(PaymentRecord(date: day0, amount: 60, method: "Zelle"))
        XCTAssertEqual(doc.amountPaid, 100)
        XCTAssertEqual(doc.balanceDue, 0)
        XCTAssertEqual(doc.status, .paid)
        XCTAssertEqual(doc.effectiveStatus(asOf: day0, calendar: cal), .paid)
        XCTAssertThrowsError(try doc.addPayment(PaymentRecord(date: day0, amount: 0.01, method: "Cash")))
    }

    func testStatusMovesToPartialThenPaid() throws {
        var doc = invoice(total: 250)
        doc.setStatus(.sent, on: day0)
        try doc.addPayment(PaymentRecord(date: day0, amount: 50, method: "Check", isDeposit: true))
        XCTAssertEqual(doc.effectiveStatus(asOf: day0, calendar: cal), .partial)
        XCTAssertEqual(doc.status, .sent) // stored status stays sent until fully paid
        try doc.addPayment(PaymentRecord(date: day0.addingTimeInterval(86_400), amount: 200, method: "Venmo"))
        XCTAssertEqual(doc.status, .paid)
        XCTAssertEqual(doc.effectiveStatus(asOf: day0, calendar: cal), .paid)
        XCTAssertNotNil(doc.paidDate)
        XCTAssertEqual(doc.number, "INV-0001")
        XCTAssertEqual(doc.totals.total, 250)
    }

    func testPartialPastDueIsOverdueAndOutstandingUsesBalance() throws {
        var lib = Library()
        var doc = try lib.create(.invoice, on: day0, isPro: true, calendar: cal)
        doc.items = [LineItem(title: "Job", unitPrice: 200)]
        doc.dueDate = day0
        doc.setStatus(.sent, on: day0)
        lib.update(doc)
        try lib.addPayment(to: doc.id, PaymentRecord(date: day0, amount: 50, method: "Venmo"))
        let later = day0.addingTimeInterval(86_400 * 3)
        XCTAssertEqual(lib.document(doc.id)?.effectiveStatus(asOf: later, calendar: cal), .overdue)
        let o = lib.outstanding(asOf: later, calendar: cal)
        XCTAssertEqual(o["USD"]?.overdue, 150)
        XCTAssertEqual(o["USD"]?.open, 0)
        XCTAssertEqual(lib.document(doc.id)?.number, doc.number)
        XCTAssertEqual(lib.document(doc.id)?.totals.total, 200)
    }

    func testDepositOnEstimateCarriesOverOnConvert() throws {
        var lib = Library()
        var est = try lib.create(.estimate, on: day0, isPro: true, calendar: cal)
        est.items = [LineItem(title: "Water heater", unitPrice: 1_450)]
        lib.update(est)
        try lib.addPayment(to: est.id, PaymentRecord(date: day0, amount: 200, method: "Cash App", note: "Deposit", isDeposit: true))
        let inv = try lib.convertToInvoice(estimateID: est.id, on: day0.addingTimeInterval(86_400), calendar: cal)
        XCTAssertEqual(inv.payments.count, 1)
        XCTAssertEqual(inv.payments[0].amount, 200)
        XCTAssertTrue(inv.payments[0].isDeposit)
        XCTAssertEqual(inv.payments[0].method, "Cash App")
        XCTAssertNotEqual(inv.payments[0].id, lib.document(est.id)?.payments[0].id)
        XCTAssertEqual(inv.amountPaid, 200)
        XCTAssertEqual(inv.balanceDue, 1_250)
        XCTAssertEqual(inv.totals.total, 1_450)
        XCTAssertEqual(inv.effectiveStatus(asOf: day0, calendar: cal), .partial)
        // estimate still has its own deposit; converting again returns the same invoice
        XCTAssertEqual(try lib.convertToInvoice(estimateID: est.id, on: day0, calendar: cal).id, inv.id)
        XCTAssertEqual(lib.document(est.id)?.payments.count, 1)
    }

    func testInvoiceNumbersAndTotalsDoNotDriftWhenPaying() throws {
        var lib = Library()
        var doc = try lib.create(.invoice, on: day0, isPro: true, calendar: cal)
        doc.items = [LineItem(title: "A", quantity: 2, unitPrice: 40), LineItem(title: "B", unitPrice: 10, taxable: false)]
        doc.taxes = [TaxLine(name: "Tax", ratePercent: 10)]
        lib.update(doc)
        let number = doc.number
        let total = lib.document(doc.id)!.totals.total
        XCTAssertEqual(number, "INV-0001")
        try lib.addPayment(to: doc.id, PaymentRecord(date: day0, amount: 25, method: "Zelle"))
        let after = lib.document(doc.id)!
        XCTAssertEqual(after.number, number)
        XCTAssertEqual(after.totals.total, total)
        XCTAssertEqual(after.items.count, 2)
        XCTAssertEqual(lib.counters.nextInvoice, 2)
        // rejected payment leaves everything unchanged
        let snapshot = after
        XCTAssertThrowsError(try lib.addPayment(to: doc.id, PaymentRecord(date: day0, amount: 10_000, method: "Venmo")))
        XCTAssertEqual(lib.document(doc.id), snapshot)
    }

    func testManualMarkPaidWithoutPaymentRowsStaysPaid() {
        var doc = invoice(total: 80)
        doc.setStatus(.paid, on: day0)
        XCTAssertEqual(doc.payments.count, 0)
        XCTAssertEqual(doc.effectiveStatus(asOf: day0.addingTimeInterval(86_400 * 40), calendar: cal), .paid)
    }

    func testKRWRoundingDoesNotLetPaymentsExceed() throws {
        var doc = invoice(total: 10_000, currency: "KRW")
        try doc.addPayment(PaymentRecord(date: day0, amount: 3_333, method: "Transfer"))
        try doc.addPayment(PaymentRecord(date: day0, amount: 6_667, method: "Transfer"))
        XCTAssertEqual(doc.amountPaid, 10_000)
        XCTAssertEqual(doc.balanceDue, 0)
        XCTAssertThrowsError(try doc.addPayment(PaymentRecord(date: day0, amount: 1, method: "Transfer")))
    }

    func testLegacyLibraryDecodesWithoutPayments() throws {
        let json = """
        {"version":1,"freeDocumentsUsed":0,"counters":{"nextEstimate":1,"nextInvoice":1},"clients":[],"documents":[],"profile":{"businessName":"A","ownerName":"","phone":"","email":"","address":"","website":"","registrationNumber":"","paymentInstructions":"","defaultNotes":"","currencyCode":"USD","paymentTermsDays":14,"estimateValidDays":30,"defaultTaxes":[],"trade":"handyman"}}
        """.data(using: .utf8)!
        let lib = try Library.decode(json)
        XCTAssertEqual(lib.profile.paymentMethods, [])
    }
}
