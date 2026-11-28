import Foundation

/// Point in pixel space of the source photo (top-left origin).
public struct Point: Equatable, Hashable, Sendable, Codable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public func distance(to o: Point) -> Double {
        let dx = x - o.x, dy = y - o.y
        return (dx * dx + dy * dy).squareRoot()
    }
}

/// Rectangle in source-photo pixels (used for the region of interest).
public struct Rect: Equatable, Sendable, Codable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var maxX: Double { x + width }
    public var maxY: Double { y + height }

    public func contains(_ p: Point) -> Bool {
        p.x >= x && p.x <= maxX && p.y >= y && p.y <= maxY
    }

    /// Normalises a rect drawn in any direction and clamps it inside `width × height`.
    public static func normalized(from a: Point, to b: Point, boundsWidth w: Double, boundsHeight h: Double) -> Rect {
        let x0 = max(0, min(w, min(a.x, b.x))), x1 = max(0, min(w, max(a.x, b.x)))
        let y0 = max(0, min(h, min(a.y, b.y))), y1 = max(0, min(h, max(a.y, b.y)))
        return Rect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
    }

    public var pixelRect: PixelRect {
        PixelRect(x: Int(x.rounded(.down)), y: Int(y.rounded(.down)),
                  width: Int(width.rounded(.up)), height: Int(height.rounded(.up)))
    }
}

/// One counted round cross-section.
public struct Detection: Equatable, Hashable, Sendable, Codable, Identifiable {
    public enum Source: String, Sendable, Codable {
        case automatic
        case manual
    }

    public var id: UUID
    public var center: Point
    public var radius: Double
    /// 0...1 combined size / fill / colour similarity score. Manual dots are 1.
    public var score: Double
    public var isUncertain: Bool
    public var source: Source

    public init(id: UUID = UUID(), center: Point, radius: Double, score: Double, isUncertain: Bool, source: Source) {
        self.id = id
        self.center = center
        self.radius = radius
        self.score = score
        self.isUncertain = isUncertain
        self.source = source
    }
}
