import XCTest
@testable import LightMeterCore

final class LightMathTests: XCTestCase {
    func testDaylightPPFDAndConstantDLI() throws {
        let ppfd = try XCTUnwrap(
            LightMath.ppfd(lux: 5_400, luxPerPPFD: LightMath.daylightLuxPerPPFD)
        )
        XCTAssertEqual(ppfd, 100, accuracy: 0.000_001)
        XCTAssertEqual(try XCTUnwrap(LightMath.dli(ppfd: ppfd, hours: 12)), 4.32, accuracy: 0.000_001)
    }

    func testRejectsInvalidInput() {
        XCTAssertNil(LightMath.ppfd(lux: -1, luxPerPPFD: 54))
        XCTAssertNil(LightMath.ppfd(lux: .infinity, luxPerPPFD: 54))
        XCTAssertNil(LightMath.ppfd(lux: 1, luxPerPPFD: 0))
        XCTAssertNil(LightMath.dli(ppfd: .nan, hours: 12))
        XCTAssertNil(LightMath.dli(ppfd: 100, hours: -1))
        XCTAssertNil(LightMath.dli(ppfd: 100, hours: 25))
    }

    func testPhysicalBoundaryValues() throws {
        XCTAssertEqual(try XCTUnwrap(LightMath.ppfd(lux: 0, luxPerPPFD: 54)), 0)
        XCTAssertEqual(try XCTUnwrap(LightMath.dli(ppfd: 100, hours: 0)), 0)
        XCTAssertEqual(try XCTUnwrap(LightMath.dli(ppfd: 100, hours: 24)), 8.64, accuracy: 0.000_001)
    }
}
