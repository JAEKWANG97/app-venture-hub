import XCTest
@testable import InvoiceCore

final class MoneyTests: XCTestCase {
    func d(_ s: String) -> Decimal { Decimal(string: s, locale: Locale(identifier: "en_US_POSIX"))! }

    func testRoundHalfAwayFromZero() {
        XCTAssertEqual(Money.round(d("2.345"), scale: 2), d("2.35"))
        XCTAssertEqual(Money.round(d("2.344"), scale: 2), d("2.34"))
        XCTAssertEqual(Money.round(d("-2.345"), scale: 2), d("-2.35"))
        XCTAssertEqual(Money.round(d("0.125"), scale: 2), d("0.13"))   // Double would give 0.12
        XCTAssertEqual(Money.round(d("1.005"), scale: 2), d("1.01"))   // classic binary-float trap
    }

    func testRoundToCurrencyMinorUnits() {
        XCTAssertEqual(Money.round(d("1234.5"), currencyCode: "KRW"), d("1235"))
        XCTAssertEqual(Money.round(d("99.499"), currencyCode: "JPY"), d("99"))
        XCTAssertEqual(Money.round(d("1.2345"), currencyCode: "KWD"), d("1.235"))
        XCTAssertEqual(Money.round(d("10.005"), currencyCode: "usd"), d("10.01"))
        XCTAssertEqual(Money.minorUnits(for: "EUR"), 2)
    }

    func testDecimalIsExactWhereDoubleIsNot() {
        let tenths = (0..<10).reduce(Decimal(0)) { acc, _ in acc + d("0.1") }
        XCTAssertEqual(tenths, 1)
    }

    func testParseUSAndEuropeanStyles() {
        XCTAssertEqual(Money.parse("1,234.50"), d("1234.50"))
        XCTAssertEqual(Money.parse("1.234,50"), d("1234.50"))
        XCTAssertEqual(Money.parse("12,5"), d("12.5"))
        XCTAssertEqual(Money.parse("1,250"), d("1250"))
        XCTAssertEqual(Money.parse("1,250,000"), d("1250000"))
        XCTAssertEqual(Money.parse("$ 75"), d("75"))
        XCTAssertEqual(Money.parse("₩120,000"), d("120000"))
        XCTAssertEqual(Money.parse("8.875"), d("8.875"))
        XCTAssertEqual(Money.parse("-3.5"), d("-3.5"))
        XCTAssertEqual(Money.parse(".5"), d("0.5"))
        XCTAssertNil(Money.parse(""))
        XCTAssertNil(Money.parse("abc"))
        XCTAssertNil(Money.parse("."))
        XCTAssertNil(Money.parse("1.2.3a"))
    }

    func testPlainString() {
        XCTAssertEqual(Money.plainString(d("1234.5"), scale: 2), "1234.50")
        XCTAssertEqual(Money.plainString(d("0"), scale: 2), "0.00")
        XCTAssertEqual(Money.plainString(d("-12.345"), scale: 2), "-12.35")
        XCTAssertEqual(Money.plainString(d("120000"), scale: 0), "120000")
        XCTAssertEqual(Money.plainString(d("0.004"), scale: 2), "0.00")
    }

    func testCurrencyFormattingByLocale() {
        let us = CurrencyFormatter(currencyCode: "USD", locale: Locale(identifier: "en_US")).string(d("1234.5"))
        XCTAssertTrue(us.contains("$") && us.contains("1,234.50"), us)
        let gb = CurrencyFormatter(currencyCode: "GBP", locale: Locale(identifier: "en_GB")).string(d("980"))
        XCTAssertTrue(gb.contains("£") && gb.contains("980.00"), gb)
        let kr = CurrencyFormatter(currencyCode: "KRW", locale: Locale(identifier: "ko_KR")).string(d("120000.4"))
        XCTAssertTrue(kr.contains("120,000") && !kr.contains("."), kr)
        let au = CurrencyFormatter(currencyCode: "AUD", locale: Locale(identifier: "en_AU")).string(d("10.005"))
        XCTAssertTrue(au.contains("10.01"), au)
    }

    func testNumberText() {
        XCTAssertEqual(NumberText.string(d("2.5"), locale: Locale(identifier: "en_US")), "2.5")
        XCTAssertEqual(NumberText.string(d("8.875"), locale: Locale(identifier: "en_US")), "8.875")
        XCTAssertEqual(NumberText.string(d("3"), locale: Locale(identifier: "en_US")), "3")
    }
}
