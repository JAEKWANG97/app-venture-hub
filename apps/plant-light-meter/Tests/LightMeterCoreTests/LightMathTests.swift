import XCTest
import LightMeterCore

final class LightMathTests: XCTestCase {
    func testDaylightPPFDAndConstantDLI() throws {
        let ppfd = try XCTUnwrap(
            LightMath.ppfd(lux: 5_400, k: LightMath.daylightK)
        )
        XCTAssertEqual(ppfd, 100, accuracy: 0.000_001)
        XCTAssertEqual(try XCTUnwrap(LightMath.dli(ppfd: ppfd, hours: 12)), 4.32, accuracy: 0.000_001)
    }

    func testRejectsInvalidInput() {
        XCTAssertNil(LightMath.ppfd(lux: -1, k: LightMath.daylightK))
        XCTAssertNil(LightMath.ppfd(lux: .infinity, k: LightMath.daylightK))
        XCTAssertNil(LightMath.ppfd(lux: 1, k: 0))
        XCTAssertNil(LightMath.dli(ppfd: .nan, hours: 12))
        XCTAssertNil(LightMath.dli(ppfd: 100, hours: -1))
        XCTAssertNil(LightMath.dli(ppfd: 100, hours: 25))
    }

    func testPhysicalBoundaryValues() throws {
        XCTAssertEqual(try XCTUnwrap(LightMath.ppfd(lux: 0, k: LightMath.daylightK)), 0)
        XCTAssertEqual(try XCTUnwrap(LightMath.dli(ppfd: 100, hours: 0)), 0)
        XCTAssertEqual(try XCTUnwrap(LightMath.dli(ppfd: 100, hours: 24)), 8.64, accuracy: 0.000_001)
    }
}
