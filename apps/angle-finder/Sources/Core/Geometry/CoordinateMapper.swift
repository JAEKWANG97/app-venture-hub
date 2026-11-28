import Foundation

/// Width/height pair (Foundation-only stand-in for `CGSize`).
public struct Size2D: Equatable, Hashable, Codable, Sendable {
    public var width: Double
    public var height: Double

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }

    public static let zero = Size2D(width: 0, height: 0)
    public var isEmpty: Bool { width <= 0 || height <= 0 }
    public var aspectRatio: Double { height > 0 ? width / height : 0 }
}

/// Axis-aligned rectangle (Foundation-only stand-in for `CGRect`).
public struct Rect2D: Equatable, Hashable, Codable, Sendable {
    public var origin: Point2D
    public var size: Size2D

    public init(origin: Point2D, size: Size2D) {
        self.origin = origin
        self.size = size
    }

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.init(origin: Point2D(x: x, y: y), size: Size2D(width: width, height: height))
    }

    public static let zero = Rect2D(origin: .zero, size: .zero)
    public var minX: Double { origin.x }
    public var minY: Double { origin.y }
    public var maxX: Double { origin.x + size.width }
    public var maxY: Double { origin.y + size.height }
    public var midX: Double { origin.x + size.width / 2 }
    public var midY: Double { origin.y + size.height / 2 }
    public var center: Point2D { Point2D(x: midX, y: midY) }

    public func contains(_ p: Point2D) -> Bool {
        p.x >= minX && p.x <= maxX && p.y >= minY && p.y <= maxY
    }
}

/// Maps between normalized image coordinates (`[0,1] × [0,1]`, origin top-left) and
/// view coordinates for an image drawn aspect-fit inside a view, then zoomed
/// (1.0x–5.0x, about the view center) and panned (in view points).
///
/// Storing measurement handles in normalized space keeps them stable across rotation,
/// zoom, pan and export at full pixel resolution.
public struct CoordinateMapper: Equatable, Sendable {
    public static let minZoom: Double = 1.0
    public static let maxZoom: Double = 5.0

    public var imageSize: Size2D {
        didSet { clampPan() }
    }
    public var viewSize: Size2D {
        didSet { clampPan() }
    }
    public private(set) var zoom: Double
    public private(set) var pan: Vector2D

    public init(imageSize: Size2D, viewSize: Size2D, zoom: Double = 1, pan: Vector2D = Vector2D(dx: 0, dy: 0)) {
        self.imageSize = imageSize
        self.viewSize = viewSize
        self.zoom = Self.clampZoom(zoom)
        self.pan = pan
        clampPan()
    }

    // MARK: Geometry

    public static func clampZoom(_ value: Double) -> Double {
        guard value.isFinite else { return minZoom }
        return min(maxZoom, max(minZoom, value))
    }

    /// Largest rect with the image's aspect ratio centered inside `viewSize`.
    public static func aspectFitRect(imageSize: Size2D, in viewSize: Size2D) -> Rect2D {
        guard !imageSize.isEmpty, !viewSize.isEmpty else { return .zero }
        let scale = min(viewSize.width / imageSize.width, viewSize.height / imageSize.height)
        let w = imageSize.width * scale
        let h = imageSize.height * scale
        return Rect2D(x: (viewSize.width - w) / 2, y: (viewSize.height - h) / 2, width: w, height: h)
    }

    /// The aspect-fit rect at 1x zoom and no pan.
    public var fitRect: Rect2D { Self.aspectFitRect(imageSize: imageSize, in: viewSize) }

    /// Where the image is actually drawn after zoom and pan.
    public var displayedRect: Rect2D { displayedRect(zoom: zoom, pan: pan) }

    /// View points per image pixel at the current zoom.
    public var pointsPerPixel: Double {
        imageSize.width > 0 ? displayedRect.size.width / imageSize.width : 0
    }

    private func displayedRect(zoom: Double, pan: Vector2D) -> Rect2D {
        let fit = fitRect
        let cx = viewSize.width / 2
        let cy = viewSize.height / 2
        return Rect2D(
            x: cx + (fit.minX - cx) * zoom + pan.dx,
            y: cy + (fit.minY - cy) * zoom + pan.dy,
            width: fit.size.width * zoom,
            height: fit.size.height * zoom
        )
    }

    // MARK: Conversions

    public func viewPoint(fromNormalized p: Point2D) -> Point2D {
        let r = displayedRect
        return Point2D(x: r.minX + p.x * r.size.width, y: r.minY + p.y * r.size.height)
    }

    /// Converts a view point to normalized image space. Clamped to `[0,1]` by default so
    /// handles can never be dragged off the image.
    public func normalizedPoint(fromView p: Point2D, clamped: Bool = true) -> Point2D {
        let r = displayedRect
        guard r.size.width > 0, r.size.height > 0 else { return .zero }
        let n = Point2D(x: (p.x - r.minX) / r.size.width, y: (p.y - r.minY) / r.size.height)
        return clamped ? Self.clampNormalized(n) : n
    }

    public func imagePixelPoint(fromNormalized p: Point2D) -> Point2D {
        Point2D(x: p.x * imageSize.width, y: p.y * imageSize.height)
    }

    public func normalizedPoint(fromImagePixel p: Point2D) -> Point2D {
        guard !imageSize.isEmpty else { return .zero }
        return Point2D(x: p.x / imageSize.width, y: p.y / imageSize.height)
    }

    public static func clampNormalized(_ p: Point2D) -> Point2D {
        Point2D(x: min(1, max(0, p.x)), y: min(1, max(0, p.y)))
    }

    // MARK: Zoom & pan

    /// Sets zoom (clamped to 1x–5x). When `anchor` (a view point) is given, the image
    /// point under the anchor stays fixed on screen as far as pan clamping allows.
    public mutating func setZoom(_ newZoom: Double, anchor: Point2D? = nil) {
        let z = Self.clampZoom(newZoom)
        guard let anchor else {
            let ratio = z / zoom
            zoom = z
            pan = pan * ratio
            clampPan()
            return
        }
        let n = normalizedPoint(fromView: anchor, clamped: false)
        zoom = z
        let r = displayedRect(zoom: z, pan: Vector2D(dx: 0, dy: 0))
        let unpanned = Point2D(x: r.minX + n.x * r.size.width, y: r.minY + n.y * r.size.height)
        pan = Vector2D(from: unpanned, to: anchor)
        clampPan()
    }

    /// Adds a translation (in view points), clamped so the image never leaves the view.
    public mutating func pan(by delta: Vector2D) {
        pan = Vector2D(dx: pan.dx + delta.dx, dy: pan.dy + delta.dy)
        clampPan()
    }

    public mutating func setPan(_ value: Vector2D) {
        pan = value
        clampPan()
    }

    public mutating func reset() {
        zoom = Self.minZoom
        pan = Vector2D(dx: 0, dy: 0)
    }

    /// Maximum |pan| per axis: half of how much the zoomed image overflows the view.
    public var maxPan: Vector2D {
        let fit = fitRect
        return Vector2D(
            dx: max(0, (fit.size.width * zoom - viewSize.width) / 2),
            dy: max(0, (fit.size.height * zoom - viewSize.height) / 2)
        )
    }

    private mutating func clampPan() {
        let m = maxPan
        pan = Vector2D(dx: min(m.dx, max(-m.dx, pan.dx)), dy: min(m.dy, max(-m.dy, pan.dy)))
    }
}
