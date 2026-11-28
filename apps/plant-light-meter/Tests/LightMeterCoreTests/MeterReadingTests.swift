import Foundation
import XCTest
import LightMeterCore

final class MeterReadingTests: XCTestCase {
    func testProjectedDLIAndDisplay() throws {
        let locale = Locale(identifier: "en_US")
        let reading = MeterReading(lux: 5_400, hours: 12, source: .daylight, kind: .manual)
        XCTAssertEqual(MeterInput.format(try XCTUnwrap(reading.ppfd), locale: locale, fractionDigits: 1), "100")
        XCTAssertEqual(MeterInput.format(try XCTUnwrap(reading.projectedDLI), locale: locale, fractionDigits: 2), "4.32")
        let dli = try XCTUnwrap(LightMath.dli(ppfd: 250, hours: 16))
        XCTAssertEqual(MeterInput.format(dli, locale: locale, fractionDigits: 2), "14.4")
    }

    func testUnsupportedSourceAndCameraDoNotInventUnits() {
        let unknown = MeterReading(lux: 5_400, hours: 12, source: .unknown, kind: .manual)
        XCTAssertEqual(unknown.lux, 5_400)
        XCTAssertNil(unknown.ppfd)
        XCTAssertNil(unknown.projectedDLI)
        for kind in [MeasurementKind.relative, .cameraEstimate] {
            let result = MeterReading(lux: 5_400, hours: 12, source: .daylight, kind: kind)
            XCTAssertNil(result.lux)
            XCTAssertNil(result.ppfd)
            XCTAssertNil(result.projectedDLI)
        }
    }

    func testPresetCoefficientsAndBounds() throws {
        XCTAssertEqual(try XCTUnwrap(LightSource.coolWhiteFluorescent.k), 0.0135, accuracy: 0.000001)
        for source in LightSource.allCases where source != .unknown {
            XCTAssertNotNil(source.source)
            XCTAssertNotNil(source.version)
        }
        for lux in [-1.0, .nan, .infinity] {
            XCTAssertNil(MeterReading(lux: lux, hours: 12, source: .daylight, kind: .manual).lux)
        }
        for hours in [-1.0, 24.01, .nan, .infinity] {
            XCTAssertNil(MeterReading(lux: 100, hours: hours, source: .daylight, kind: .manual).projectedDLI)
        }
    }

    func testLocaleInputAndNoStaleValue() {
        let de = Locale(identifier: "de_DE")
        XCTAssertEqual(MeterInput.decimal("5,4", locale: de), 5.4)
        XCTAssertNil(MeterInput.decimal("5,", locale: de))
        XCTAssertNil(MeterInput.decimal("5.4", locale: de))
        XCTAssertNil(MeterInput.decimal("1,2oops", locale: de))
        XCTAssertNil(MeterInput.decimal("", locale: de))
    }
}
