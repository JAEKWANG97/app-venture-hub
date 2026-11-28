import Foundation
import XCTest

/// Isolated, throw-away `UserDefaults` suite per test.
func makeEphemeralDefaults(file: StaticString = #file, line: UInt = #line) -> UserDefaults {
    let name = "TrueAngleTests.\(UUID().uuidString)"
    guard let defaults = UserDefaults(suiteName: name) else {
        XCTFail("Could not create UserDefaults suite", file: file, line: line)
        return .standard
    }
    defaults.removePersistentDomain(forName: name)
    return defaults
}
