import XCTest
@testable import CounterCore

final class CountSheetTests: XCTestCase {
    private func sheet() -> CountSheet {
        CountSheet(detections: [
            Detection(center: Point(x: 10, y: 10), radius: 8, score: 0.9, isUncertain: false, source: .automatic),
            Detection(center: Point(x: 30, y: 10), radius: 8, score: 0.6, isUncertain: true, source: .automatic),
            Detection(center: Point(x: 50, y: 10), radius: 8, score: 0.9, isUncertain: false, source: .automatic),
        ], itemRadius: 8)
    }

    func testTapOnDotRemovesIt() {
        var s = sheet()
        guard case .removed = s.tap(at: Point(x: 31, y: 11)) else { return XCTFail() }
        XCTAssertEqual(s.count, 2)
        XCTAssertEqual(s.removedCount, 1)
        XCTAssertEqual(s.uncertainCount, 0)
    }

    func testTapOnEmptyAddsManualDotAndKeepsReadingOrder() {
        var s = sheet()
        guard case let .added(d) = s.tap(at: Point(x: 20, y: 40)) else { return XCTFail() }
        XCTAssertEqual(d.source, .manual)
        XCTAssertEqual(s.count, 4)
        XCTAssertEqual(s.addedCount, 1)
        XCTAssertEqual(s.number(of: d.id), 4)
    }

    func testRemovingManualDotUndoesAddition() {
        var s = sheet()
        s.tap(at: Point(x: 20, y: 40))
        s.tap(at: Point(x: 20, y: 40))
        XCTAssertEqual(s.count, 3)
        XCTAssertEqual(s.addedCount, 0)
        XCTAssertEqual(s.removedCount, 0)
    }

    func testConfirmAndRemoveAllUncertain() {
        var s = sheet()
        let id = s.detections[1].id
        s.confirm(id: id)
        XCTAssertEqual(s.uncertainCount, 0)
        var t = sheet()
        t.removeAllUncertain()
        XCTAssertEqual(t.count, 2)
        XCTAssertEqual(t.removedCount, 1)
    }

    func testNumbersFollowReadingOrder() {
        let s = sheet()
        XCTAssertEqual(s.detections.map { s.number(of: $0.id)! }, [1, 2, 3])
        XCTAssertEqual(s.detections.first?.center.x, 10)
    }
}

final class SessionAndCSVTests: XCTestCase {
    let seoul = TimeZone(identifier: "Asia/Seoul")!
    let date = Date(timeIntervalSince1970: 1_796_000_000)

    func testSessionTotals() {
        var session = CountSession(title: "Lot A", startedAt: date)
        session.append(PhotoCount(date: date, count: 48, autoDetected: 47, added: 2, removed: 1, uncertain: 3, kind: .solid, memo: ""))
        session.append(PhotoCount(date: date, count: 52, autoDetected: 52, added: 0, removed: 0, uncertain: 1, kind: .solid, memo: ""))
        XCTAssertEqual(session.total, 100)
        XCTAssertEqual(session.totalUncertain, 4)
        session.remove(id: session.photos[0].id)
        XCTAssertEqual(session.total, 52)
        session.reset(at: date)
        XCTAssertTrue(session.isEmpty)
    }

    func testPhotoCountFromSheet() {
        var sheet = CountSheet(detections: [Detection(center: Point(x: 5, y: 5), radius: 4, score: 1, isUncertain: false, source: .automatic)], itemRadius: 4)
        sheet.tap(at: Point(x: 40, y: 40))
        let p = PhotoCount(sheet: sheet, date: date, kind: .hollow, memo: "north rack")
        XCTAssertEqual(p.count, 2)
        XCTAssertEqual(p.autoDetected, 1)
        XCTAssertEqual(p.added, 1)
        XCTAssertEqual(p.memo, "north rack")
    }

    func testCSVLayoutAndTotalRow() {
        var session = CountSession(title: "Delivery #12", startedAt: date)
        session.append(PhotoCount(date: date, count: 48, autoDetected: 47, added: 2, removed: 1, uncertain: 3, kind: .solid, memo: "D13, bundle 1"))
        session.append(PhotoCount(date: date, count: 52, autoDetected: 52, added: 0, removed: 0, uncertain: 0, kind: .hollow, memo: "say \"hi\""))
        let csv = CSVExporter.csv(for: session, timeZone: seoul)
        let lines = csv.components(separatedBy: "\r\n")
        XCTAssertEqual(lines[0], "photo,date,type,count,auto_detected,added_manually,removed,uncertain,memo")
        XCTAssertEqual(lines[1], "1,2026-11-30T09:53:20+09:00,solid,48,47,2,1,3,\"D13, bundle 1\"")
        XCTAssertEqual(lines[2], "2,2026-11-30T09:53:20+09:00,hollow,52,52,0,0,0,\"say \"\"hi\"\"\"")
        XCTAssertEqual(lines[3], "TOTAL,2026-11-30T09:53:20+09:00,,100,,,,3,Delivery #12")
        XCTAssertTrue(csv.hasSuffix("\r\n"))
    }

    func testCSVInjectionGuardAndNewlines() {
        XCTAssertEqual(CSVExporter.escape("=SUM(A1)"), "'=SUM(A1)")
        XCTAssertEqual(CSVExporter.escape("+1"), "'+1")
        XCTAssertEqual(CSVExporter.escape("line1\nline2"), "\"line1\nline2\"")
        XCTAssertEqual(CSVExporter.escape("철근 D13"), "철근 D13")
    }

    func testFileName() {
        XCTAssertEqual(CSVExporter.fileName(for: date, timeZone: seoul), "count-2026-11-30-0953.csv")
    }
}

final class QuotaTests: XCTestCase {
    private func defaults() -> UserDefaults {
        let name = "quota-\(UUID().uuidString)"
        return UserDefaults(suiteName: name)!
    }

    func testFreeLimitIsTenThenBlocked() {
        let q = CountQuota(defaults: defaults())
        XCTAssertEqual(q.remaining, 10)
        for _ in 0..<10 { XCTAssertTrue(q.recordSavedCount(isPro: false, isSample: false)) }
        XCTAssertEqual(q.remaining, 0)
        XCTAssertFalse(q.canSaveCount(isPro: false, isSample: false))
        XCTAssertFalse(q.recordSavedCount(isPro: false, isSample: false))
        XCTAssertEqual(q.used, 10)
    }

    func testProAndSamplesDoNotConsume() {
        let q = CountQuota(defaults: defaults())
        XCTAssertTrue(q.recordSavedCount(isPro: true, isSample: false))
        XCTAssertTrue(q.recordSavedCount(isPro: false, isSample: true))
        XCTAssertEqual(q.used, 0)
    }

    func testQuotaPersists() {
        let d = defaults()
        let q = CountQuota(defaults: d)
        q.recordSavedCount(isPro: false, isSample: false)
        q.recordSavedCount(isPro: false, isSample: false)
        XCTAssertEqual(CountQuota(defaults: d).remaining, 8)
        q.reset()
        XCTAssertEqual(CountQuota(defaults: d).remaining, 10)
    }

    func testPaywallPolicy() {
        XCTAssertNil(PaywallPolicy.gate(.unlimitedCounts, isPro: false, remainingFreeCounts: 3))
        XCTAssertEqual(PaywallPolicy.gate(.unlimitedCounts, isPro: false, remainingFreeCounts: 0), .unlimitedCounts)
        XCTAssertEqual(PaywallPolicy.gate(.csvExport, isPro: false, remainingFreeCounts: 10), .csvExport)
        XCTAssertNil(PaywallPolicy.gate(.csvExport, isPro: true, remainingFreeCounts: 0))
    }
}
