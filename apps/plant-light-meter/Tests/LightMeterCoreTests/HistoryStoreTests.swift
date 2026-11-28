import Foundation
import XCTest
import LightMeterCore

final class HistoryStoreTests: XCTestCase {
    func testRoundTripAndDelete() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let file = directory.appendingPathComponent("history.json")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = HistoryStore(file: file)
        XCTAssertEqual(try store.load(), [])
        let record = try XCTUnwrap(MeasurementRecord(manualLux: 5_400, hours: 12,
                                                         source: .daylight, location: " Shelf "))
        XCTAssertEqual(record.locationLabel, "Shelf")
        XCTAssertEqual(record.kind, .manual)
        XCTAssertEqual(record.sourceVersion, LightSource.daylight.version)
        XCTAssertEqual(record.conversionK, LightMath.daylightK)
        XCTAssertEqual(try XCTUnwrap(record.projectedDLI), 4.32, accuracy: 0.000001)
        XCTAssertEqual(try store.append(record), [record])
        XCTAssertEqual(try HistoryStore(file: file).load(), [record])
        try store.deleteAll()
        try store.deleteAll()
        XCTAssertEqual(try store.load(), [])
    }

    func testInvalidAndUnknownInput() throws {
        XCTAssertNil(MeasurementRecord(manualLux: .nan, hours: 12, source: .daylight, location: ""))
        let unknown = try XCTUnwrap(MeasurementRecord(manualLux: 100, hours: 12,
                                                          source: .unknown, location: ""))
        XCTAssertEqual(unknown.lux, 100)
        XCTAssertNil(unknown.ppfd)
        XCTAssertNil(unknown.projectedDLI)
    }

    func testCorruptFileIsNotOverwrittenOnAppend() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let file = directory.appendingPathComponent("history.json")
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let corrupt = Data("invalid data".utf8)
        try corrupt.write(to: file)
        let record = try XCTUnwrap(MeasurementRecord(manualLux: 5_400, hours: 12,
                                                         source: .daylight, location: ""))
        let store = HistoryStore(file: file)
        XCTAssertThrowsError(try store.append(record))
        XCTAssertEqual(try Data(contentsOf: file), corrupt)
    }
}
