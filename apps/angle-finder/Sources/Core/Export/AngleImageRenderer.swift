import CoreTransferable
import SwiftUI
import TrueAngleCore
import UIKit
import UniformTypeIdentifiers

/// A 3-point angle measurement in normalized image coordinates.
struct AngleMeasurement: Equatable {
    var vertex: Point2D
    var armA: Point2D
    var armB: Point2D

    static let `default` = AngleMeasurement(
        vertex: Point2D(x: 0.35, y: 0.62),
        armA: Point2D(x: 0.75, y: 0.62),
        armB: Point2D(x: 0.58, y: 0.30)
    )

    /// Interior angle computed in **pixel** space (normalized space is anisotropic).
    func interiorDegrees(imageSize: Size2D) -> Double? {
        func px(_ p: Point2D) -> Point2D { Point2D(x: p.x * imageSize.width, y: p.y * imageSize.height) }
        return AngleMath.interiorAngle(vertex: px(vertex), armA: px(armA), armB: px(armB))
    }
}

/// Composes a high-resolution annotated image (original pixel size, **no watermark**).
enum AngleImageRenderer {
    struct Style {
        var lineColor: UIColor = UIColor(red: 1.0, green: 0.78, blue: 0.0, alpha: 1)   // high-vis amber
        var arcColor: UIColor = UIColor(red: 0.0, green: 0.85, blue: 1.0, alpha: 1)
        var handleFill: UIColor = .white
        var labelBackground: UIColor = UIColor.black.withAlphaComponent(0.72)
        var labelText: UIColor = .white
    }

    /// - Parameters:
    ///   - image: Source image (already orientation-normalized).
    ///   - measurement: Points in normalized coordinates.
    ///   - label: Pre-formatted reading, e.g. "37.5°" or "0.654 rad".
    ///   - showReflex: Draws the outer (360° − θ) arc instead of the interior arc.
    static func render(image: UIImage, measurement: AngleMeasurement, label: String, showReflex: Bool = false, style: Style = Style()) -> UIImage {
        let size = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1          // 1 point == 1 pixel → full-resolution export
        format.opaque = true
        let unit = max(size.width, size.height) / 1000 // resolution-independent stroke sizes

        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            image.draw(in: CGRect(origin: .zero, size: size))
            let cg = ctx.cgContext
            func px(_ p: Point2D) -> CGPoint { CGPoint(x: p.x * size.width, y: p.y * size.height) }
            let v = px(measurement.vertex), a = px(measurement.armA), b = px(measurement.armB)

            // Arms with a dark halo for contrast on any background.
            for (color, width) in [(UIColor.black.withAlphaComponent(0.55), 7 * unit), (style.lineColor, 4 * unit)] {
                cg.setStrokeColor(color.cgColor)
                cg.setLineWidth(width)
                cg.setLineCap(.round)
                cg.move(to: a); cg.addLine(to: v); cg.addLine(to: b)
                cg.strokePath()
            }

            // Arc
            let radius = min(hypot(a.x - v.x, a.y - v.y), hypot(b.x - v.x, b.y - v.y)) * 0.32
            if radius > 2 {
                let start = atan2(a.y - v.y, a.x - v.x)
                let end = atan2(b.y - v.y, b.x - v.x)
                var delta = end - start
                while delta > .pi { delta -= 2 * .pi }
                while delta < -.pi { delta += 2 * .pi }
                if showReflex { delta = delta > 0 ? delta - 2 * .pi : delta + 2 * .pi }
                cg.setStrokeColor(style.arcColor.cgColor)
                cg.setLineWidth(3 * unit)
                cg.addArc(center: v, radius: radius, startAngle: start, endAngle: start + delta, clockwise: delta < 0)
                cg.strokePath()
            }

            // Handles
            for point in [a, b, v] {
                let r = (point == v ? 9 : 7) * unit
                let rect = CGRect(x: point.x - r, y: point.y - r, width: r * 2, height: r * 2)
                cg.setFillColor(style.handleFill.cgColor)
                cg.fillEllipse(in: rect)
                cg.setStrokeColor(style.lineColor.cgColor)
                cg.setLineWidth(2.5 * unit)
                cg.strokeEllipse(in: rect)
            }

            // Label pill near the vertex, kept inside the image.
            let font = UIFont.monospacedDigitSystemFont(ofSize: 34 * unit, weight: .bold)
            let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: style.labelText]
            let text = label as NSString
            let textSize = text.size(withAttributes: attributes)
            let pad = 12 * unit
            var pill = CGRect(x: v.x + 18 * unit, y: v.y + 18 * unit, width: textSize.width + pad * 2, height: textSize.height + pad)
            pill.origin.x = min(max(0, pill.origin.x), size.width - pill.width)
            pill.origin.y = min(max(0, pill.origin.y), size.height - pill.height)
            style.labelBackground.setFill()
            UIBezierPath(roundedRect: pill, cornerRadius: pill.height / 2).fill()
            text.draw(at: CGPoint(x: pill.minX + pad, y: pill.minY + pad / 2), withAttributes: attributes)
        }
    }
}

/// Lazily rendered export for `ShareLink` (rendering happens only when the user shares).
struct AnnotatedAngleImage: Transferable {
    let image: UIImage
    let measurement: AngleMeasurement
    let label: String
    let showReflex: Bool

    func pngData() -> Data {
        AngleImageRenderer.render(image: image, measurement: measurement, label: label, showReflex: showReflex).pngData() ?? Data()
    }

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { item in
            item.pngData()
        }
        .suggestedFileName("TrueAngle.png")
    }
}
