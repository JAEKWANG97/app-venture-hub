import XCTest
@testable import InvoiceCore

final class VoiceLineParserTests: XCTestCase {
    func d(_ s: String) -> Decimal { Decimal(string: s, locale: Locale(identifier: "en_US_POSIX"))! }

    func parse(_ s: String, currency: String = "USD") -> [ParsedLineItem] {
        VoiceLineParser.parse(s, currencyCode: currency)
    }

    // MARK: - The headline examples

    func testWaterHeaterAndLabor() {
        let items = parse("water heater install fourteen fifty, labor three hours at one ten")
        XCTAssertEqual(items.count, 2)
        XCTAssertEqual(items[0].title, "Water heater install")
        XCTAssertEqual(items[0].quantity, 1)
        XCTAssertEqual(items[0].unitPrice, d("1450"))
        XCTAssertTrue(items[0].taxable)
        XCTAssertEqual(items[1].title, "Labor")
        XCTAssertEqual(items[1].quantity, 3)
        XCTAssertEqual(items[1].unit, "hr")
        XCTAssertEqual(items[1].unitPrice, d("110"))
        XCTAssertFalse(items[1].taxable)
    }

    func testDollarFormattedPrice() {
        let items = parse("faucet replacement $1,450")
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items[0].title, "Faucet replacement")
        XCTAssertEqual(items[0].unitPrice, d("1450"))
        XCTAssertEqual(items[0].quantity, 1)
    }

    func testTwoLots() {
        let items = parse("two lots of mulch at eighty five")
        XCTAssertEqual(items.count, 1, items.description)
        XCTAssertEqual(items[0].title.lowercased(), "mulch")
        XCTAssertEqual(items[0].quantity, 2)
        XCTAssertEqual(items[0].unit, "lot")
        XCTAssertEqual(items[0].unitPrice, 85)
    }

    func testKoreanWaterHeaterAndLabor() {
        let items = parse("온수기 설치 백오십만 원, 인건비 세 시간에 육만 원", currency: "KRW")
        XCTAssertEqual(items.count, 2, items.description)
        XCTAssertEqual(items[0].title, "온수기 설치")
        XCTAssertEqual(items[0].unitPrice, d("1500000"))
        XCTAssertEqual(items[1].title, "인건비")
        XCTAssertEqual(items[1].quantity, 3)
        XCTAssertEqual(items[1].unit, "hr")
        XCTAssertEqual(items[1].unitPrice, d("60000"))
        XCTAssertFalse(items[1].taxable)
    }

    // MARK: - English numbers

    func testNumberWords() {
        XCTAssertEqual(VoiceLineParser.consumeEnglishNumber(["fourteen"], at: 0)?.value, 14)
        XCTAssertEqual(VoiceLineParser.consumeEnglishNumber(["one", "hundred", "and", "ten"], at: 0)?.value, 110)
        XCTAssertEqual(VoiceLineParser.consumeEnglishNumber(["fourteen", "hundred", "fifty"], at: 0)?.value, 1450)
        XCTAssertEqual(VoiceLineParser.consumeEnglishNumber(["twenty", "two"], at: 0)?.value, 22)
        XCTAssertEqual(VoiceLineParser.consumeEnglishNumber(["twenty-two"], at: 0)?.value, 22)
        XCTAssertEqual(VoiceLineParser.consumeEnglishNumber(["two", "thousand", "fifty"], at: 0)?.value, 2050)
        XCTAssertEqual(VoiceLineParser.consumeEnglishNumber(["a", "hundred"], at: 0)?.value, 100)
        // "fourteen fifty" is two numbers, not 64
        XCTAssertEqual(VoiceLineParser.consumeEnglishNumber(["fourteen", "fifty"], at: 0)?.value, 14)
        XCTAssertEqual(VoiceLineParser.consumeEnglishNumber(["fourteen", "fifty"], at: 0)?.consumed, 1)
    }

    func testMoneyShorthand() {
        XCTAssertEqual(parse("install fourteen fifty")[0].unitPrice, 1450)
        XCTAssertEqual(parse("labor one ten")[0].unitPrice, 110)
        XCTAssertEqual(parse("service call two fifty")[0].unitPrice, 250)
        XCTAssertEqual(parse("panel inspection twenty two fifty")[0].unitPrice, 2250)
    }

    func testDigitAndKSuffix() {
        XCTAssertEqual(parse("install 1450")[0].unitPrice, 1450)
        XCTAssertEqual(parse("install $ 75")[0].unitPrice, 75)
        XCTAssertEqual(parse("install 1.5k")[0].unitPrice, 1500)
        XCTAssertEqual(parse("parts 14.50")[0].unitPrice, d("14.50"))
    }

    func testHoursAtRate() {
        let a = parse("labor 3 hours at 110")[0]
        XCTAssertEqual(a.quantity, 3)
        XCTAssertEqual(a.unit, "hr")
        XCTAssertEqual(a.unitPrice, 110)
        XCTAssertFalse(a.taxable)
        let b = parse("labour three hr @ one hundred ten")[0]
        XCTAssertEqual(b.quantity, 3)
        XCTAssertEqual(b.unitPrice, 110)
        XCTAssertFalse(b.taxable)
    }

    func testServiceCallUntaxed() {
        let item = parse("service call / trip charge eighty nine")[0]
        XCTAssertFalse(item.taxable)
        XCTAssertEqual(item.unitPrice, 89)
    }

    func testAndSplitsClausesButNotHundredAndTen() {
        let items = parse("drain cleaning a hundred and seventy five and labor two hours at ninety five")
        XCTAssertEqual(items.count, 2, items.description)
        XCTAssertEqual(items[0].unitPrice, 175)
        XCTAssertEqual(items[1].title, "Labor")
        XCTAssertEqual(items[1].quantity, 2)
        XCTAssertEqual(items[1].unitPrice, 95)
    }

    func testEmptyAndJunk() {
        XCTAssertEqual(parse(""), [])
        XCTAssertEqual(parse("   "), [])
        XCTAssertEqual(parse("hmm okay"), [])
    }

    func testMakeLine() {
        let line = ParsedLineItem(title: "Labor", quantity: 3, unit: "hr", unitPrice: 110, taxable: false).makeLine()
        XCTAssertEqual(line.title, "Labor")
        XCTAssertEqual(line.quantity, 3)
        XCTAssertEqual(line.unitPrice, 110)
        XCTAssertFalse(line.taxable)
    }

    // MARK: - Korean numbers

    func testParseKoreanNumeric() {
        XCTAssertEqual(VoiceLineParser.parseKoreanNumeric("백오십만"), d("1500000"))
        XCTAssertEqual(VoiceLineParser.parseKoreanNumeric("육만"), d("60000"))
        XCTAssertEqual(VoiceLineParser.parseKoreanNumeric("삼십만"), d("300000"))
        XCTAssertEqual(VoiceLineParser.parseKoreanNumeric("이천오백"), d("2500"))
        XCTAssertEqual(VoiceLineParser.parseKoreanNumeric("150만"), d("1500000"))
        XCTAssertEqual(VoiceLineParser.parseKoreanNumeric("만원"), d("10000"))
        XCTAssertEqual(VoiceLineParser.parseKoreanNumeric("억"), d("100000000"))
        XCTAssertEqual(VoiceLineParser.parseKoreanNumeric("백오십만원"), d("1500000"))
        XCTAssertEqual(VoiceLineParser.parseKoreanNumeric("천"), d("1000"))
        XCTAssertEqual(VoiceLineParser.parseKoreanNumeric("십일"), 11)
    }

    func testKoreanNativeQuantities() {
        let items = parse("배수구 뚫음 두 개에 십칠만 오천 원", currency: "KRW")
        // "십칠만 오천 원" may split: 170000 + 5000 as two amounts, or we want 175000.
        // Accept either a combined 175,000 or "두 개에 170000" if 오천 is dropped — we'll aim for 175000.
        XCTAssertEqual(items.count, 1, items.description)
        XCTAssertEqual(items[0].quantity, 2)
        XCTAssertEqual(items[0].unit, "ea")
        XCTAssertEqual(items[0].unitPrice, Decimal(175000))
    }

    func testDigitManWon() {
        let items = parse("수전 교체 180만 원", currency: "KRW")
        XCTAssertEqual(items.count, 1, items.description)
        XCTAssertEqual(items[0].title, "수전 교체")
        XCTAssertEqual(items[0].unitPrice, d("1800000"))
    }

    // MARK: - Photos backward compatibility

    func testLegacyPhotoFileNamesDecode() throws {
        let json = """
        {"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","kind":"invoice","number":"INV-0001",
         "issueDate":"2026-11-29T00:00:00Z","currencyCode":"USD","photoFileNames":["a.jpg","b.jpg"]}
        """
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        let doc = try dec.decode(Document.self, from: Data(json.utf8))
        XCTAssertEqual(doc.photos.map(\.originalFileName), ["a.jpg", "b.jpg"])
        XCTAssertEqual(doc.allPhotoFileNames, ["a.jpg", "b.jpg"])
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        let back = String(decoding: try enc.encode(doc), as: UTF8.self)
        XCTAssertTrue(back.contains("\"photos\""), back)
        XCTAssertFalse(back.contains("photoFileNames"), back)
    }

    func testMarkupFileNamesAreTracked() {
        let photo = JobPhoto(originalFileName: "a.jpg", markedUpFileName: "a-mark.jpg", caption: "Shut-off valve")
        XCTAssertEqual(photo.displayFileName, "a-mark.jpg")
        XCTAssertEqual(Set(photo.fileNames), ["a.jpg", "a-mark.jpg"])
        var lib = Library()
        var doc = try! lib.create(.estimate, on: Date(timeIntervalSince1970: 0), isPro: true)
        doc.photos = [photo]
        lib.update(doc)
        XCTAssertEqual(Set(lib.deleteDocument(doc.id)), ["a.jpg", "a-mark.jpg"])
    }

    func testConvertCopiesCaptionAndMarkup() throws {
        var lib = Library()
        var est = try lib.create(.estimate, on: Date(timeIntervalSince1970: 0), isPro: true)
        est.photos = [JobPhoto(originalFileName: "a.jpg", markedUpFileName: "a-mark.jpg", caption: "Leak")]
        lib.update(est)
        let inv = try lib.convertToInvoice(estimateID: est.id, on: Date(timeIntervalSince1970: 0))
        XCTAssertEqual(inv.photos.first?.caption, "Leak")
        XCTAssertEqual(inv.photos.first?.markedUpFileName, "a-mark.jpg")
        XCTAssertNotEqual(inv.photos.first?.id, est.photos.first?.id)
        // Shared files: deleting the estimate must not remove the invoice's photos.
        XCTAssertEqual(lib.deleteDocument(est.id), [])
    }
}
