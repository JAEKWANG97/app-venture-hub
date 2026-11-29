import Foundation

/// Canonical storage codes for line-item units (`ea`, `hr`, `lot`, …).
/// Display localization happens in the app (`Labels.unit`); CSV keeps these codes.
public enum UnitCode {
    private static let map: [String: String] = [
        "hour": "hr", "hours": "hr", "hr": "hr", "hrs": "hr", "시간": "hr",
        "lot": "lot", "lots": "lot", "식": "lot",
        "each": "ea", "ea": "ea", "unit": "ea", "units": "ea", "개": "ea", "대": "ea",
        "visit": "visit", "visits": "visit",
        "load": "load", "loads": "load",
        "회": "visit", // default; callers can preserve an existing `load`
        "window": "window", "windows": "window", "창": "window",
        "sqft": "sq ft", "sq ft": "sq ft", "sq": "sq ft", "㎡": "sq ft",
        "cu yd": "cu yd", "cuyd": "cu yd", "㎥": "cu yd",
    ]

    /// Returns a stable storage code for a typed or localized unit, or the trimmed input
    /// when it is a custom unit. Does not localize.
    public static func canonical(_ raw: String, preserving current: String = "") -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return trimmed }
        if !current.isEmpty {
            let currentCode = canonicalKey(current) ?? current
            if trimmed == current || trimmed.lowercased() == current.lowercased() { return currentCode }
            if canonicalKey(trimmed) == currentCode { return currentCode }
            // "회" is the Korean label for both `load` and `visit`.
            if trimmed == "회", currentCode == "load" || currentCode == "visit" { return currentCode }
        }
        return canonicalKey(trimmed) ?? trimmed
    }

    private static func canonicalKey(_ raw: String) -> String? {
        map[raw] ?? map[raw.lowercased()]
    }
}

/// Aspect-fit rectangle used by photo markup (image space stays 0…1; PDF uses the same math).
public struct FittedRect: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x; self.y = y; self.width = width; self.height = height
    }
}

public enum ImageFit {
    public static func aspectFit(contentWidth: Double, contentHeight: Double,
                                 boundsWidth: Double, boundsHeight: Double) -> FittedRect {
        guard contentWidth > 0, contentHeight > 0, boundsWidth > 0, boundsHeight > 0 else {
            return FittedRect(x: 0, y: 0, width: 0, height: 0)
        }
        let scale = min(boundsWidth / contentWidth, boundsHeight / contentHeight)
        let width = contentWidth * scale
        let height = contentHeight * scale
        return FittedRect(x: (boundsWidth - width) / 2, y: (boundsHeight - height) / 2,
                          width: width, height: height)
    }
}
