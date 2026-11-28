import Foundation

public enum LightSource: String, CaseIterable, Codable, Identifiable {
    case daylight, coolWhiteFluorescent, highPressureSodium, metalHalide, unknown
    public var id: String { rawValue }
    public var name: String {
        switch self {
        case .daylight: return "Daylight"
        case .coolWhiteFluorescent: return "Cool white fluorescent"
        case .highPressureSodium: return "Mogul-base HPS"
        case .metalHalide: return "Metal halide (not ceramic)"
        case .unknown: return "Unknown, mixed, LED or specialty"
        }
    }
    public var k: Double? {
        switch self {
        case .daylight: return LightMath.daylightK
        case .coolWhiteFluorescent: return 0.0135
        case .highPressureSodium: return 0.0122
        case .metalHalide: return 0.0141
        case .unknown: return nil
        }
    }
    public var version: String? { k == nil ? nil : "apogee-example-v1" }
    public var source: String? {
        k == nil ? nil : "https://www.apogeeinstruments.com/conversion-ppfd-to-lux/"
    }
    public var conditions: String {
        k == nil ? "No verified conversion; show lux only." :
            "Apogee example for a single matching source; for manual lux readings, not camera calibration."
    }
}

public enum MeasurementKind: String, Codable {
    case manual, relative, cameraEstimate
    public var allowsPhysicalUnits: Bool { self != .relative }
}

public struct MeterReading {
    public let lux: Double?
    public let ppfd: Double?
    public let projectedDLI: Double?
    public let hours: Double?

    public init(lux: Double?, hours: Double?, source: LightSource, kind: MeasurementKind,
                hasValidatedCameraProfile: Bool = false) {
        self.hours = hours.flatMap { $0.isFinite && (0...24).contains($0) ? $0 : nil }
        let allowsLux = kind.allowsPhysicalUnits && (kind != .cameraEstimate || hasValidatedCameraProfile)
        let validLux = lux.flatMap { $0.isFinite && $0 >= 0 && allowsLux ? $0 : nil }
        self.lux = validLux
        let estimate = validLux.flatMap { lx in source.k.flatMap { LightMath.ppfd(lux: lx, k: $0) } }
        self.ppfd = estimate
        self.projectedDLI = self.hours.flatMap { h in estimate.flatMap { LightMath.dli(ppfd: $0, hours: h) } }
    }
}

public enum MeterInput {
    // No grouping separators: keeps partially typed or ambiguous numbers from becoming a reading.
    public static func decimal(_ raw: String, locale: Locale) -> Double? {
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let separator = locale.decimalSeparator ?? "."
        let escaped = NSRegularExpression.escapedPattern(for: separator)
        let pattern = "^-?(?:[0-9]+(?:" + escaped + "[0-9]+)?|" + escaped + "[0-9]+)$"
        guard cleaned.range(of: pattern, options: .regularExpression) != nil,
              let value = Double(cleaned.replacingOccurrences(of: separator, with: ".")),
              value.isFinite else { return nil }
        return value
    }

    public static func format(_ value: Double, locale: Locale, fractionDigits: Int) -> String {
        value.formatted(.number.precision(.fractionLength(0...fractionDigits)).locale(locale))
    }
}
