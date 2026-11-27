import TrueAngleCore
import UIKit

/// Generates a high-contrast woodworking / geometry test image entirely in code.
///
/// Lets users — and App Store reviewers — try 3-point photo measurement immediately,
/// without granting photo-library access. Contains known angles (90°, 45°, 30°/60°, 120°)
/// so results can be sanity-checked. Never counts against the free photo quota.
enum SamplePhotoGenerator {
    static let defaultSize = CGSize(width: 1800, height: 1350)

    /// Normalized points (vertex, armA, armB) that land exactly on the 60° corner of the
    /// set square, used to pre-place handles on the sample photo.
    static let suggestedMeasurement = AngleMeasurement(
        vertex: .init(x: 0.18, y: 0.80),
        armA: .init(x: 0.52, y: 0.80),
        armB: .init(x: 0.18 + 0.17, y: 0.80 - 0.17 * 1.7320508 * (1800.0 / 1350.0))
    )

    static func make(size: CGSize = defaultSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let cg = ctx.cgContext
            let w = size.width, h = size.height

            // Plywood background: warm gradient + grain lines.
            let colors = [UIColor(red: 0.86, green: 0.70, blue: 0.48, alpha: 1).cgColor,
                          UIColor(red: 0.74, green: 0.55, blue: 0.33, alpha: 1).cgColor]
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1]) {
                cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: w, y: h), options: [])
            }
            cg.setStrokeColor(UIColor(red: 0.55, green: 0.38, blue: 0.20, alpha: 0.25).cgColor)
            cg.setLineWidth(2)
            for i in stride(from: CGFloat(0), to: h, by: 22) {
                cg.move(to: CGPoint(x: 0, y: i))
                cg.addCurve(to: CGPoint(x: w, y: i + 18),
                            control1: CGPoint(x: w * 0.3, y: i + sin(i) * 14),
                            control2: CGPoint(x: w * 0.7, y: i - cos(i) * 14))
            }
            cg.strokePath()

            // 30-60-90 set square (dark, high contrast) — 60° corner at bottom-left.
            let s = suggestedMeasurement
            let p0 = CGPoint(x: s.vertex.x * w, y: s.vertex.y * h)
            let p1 = CGPoint(x: s.armA.x * w, y: s.armA.y * h)
            let leg = p1.x - p0.x
            let apex = CGPoint(x: p0.x + leg * 0.5, y: p0.y - leg * 0.5 * 1.7320508) // 60° at p0
            let tri = UIBezierPath()
            tri.move(to: p0); tri.addLine(to: p1); tri.addLine(to: apex); tri.close()
            UIColor(red: 0.10, green: 0.12, blue: 0.16, alpha: 0.92).setFill()
            tri.fill()
            UIColor.white.setStroke()
            tri.lineWidth = 6
            tri.stroke()

            // Mitre joint: two boards meeting at 90° with a 45° cut line.
            let boardColor = UIColor(red: 0.98, green: 0.96, blue: 0.90, alpha: 1)
            let boardA = UIBezierPath(rect: CGRect(x: w * 0.60, y: h * 0.15, width: w * 0.30, height: h * 0.10))
            let boardB = UIBezierPath(rect: CGRect(x: w * 0.80, y: h * 0.15, width: w * 0.10, height: h * 0.45))
            boardColor.setFill(); boardA.fill(); boardB.fill()
            UIColor.black.setStroke()
            boardA.lineWidth = 5; boardA.stroke()
            boardB.lineWidth = 5; boardB.stroke()
            let mitre = UIBezierPath()
            mitre.move(to: CGPoint(x: w * 0.80, y: h * 0.25))
            mitre.addLine(to: CGPoint(x: w * 0.90, y: h * 0.15))
            mitre.lineWidth = 5
            UIColor.red.setStroke()
            mitre.stroke()

            // 120° hexagon corner reference.
            let hex = UIBezierPath()
            let c = CGPoint(x: w * 0.68, y: h * 0.76), r = h * 0.14
            for k in 0..<6 {
                let ang = CGFloat(k) * .pi / 3
                let pt = CGPoint(x: c.x + r * cos(ang), y: c.y + r * sin(ang))
                k == 0 ? hex.move(to: pt) : hex.addLine(to: pt)
            }
            hex.close()
            UIColor(red: 0.0, green: 0.45, blue: 0.85, alpha: 0.9).setFill()
            hex.fill()
            UIColor.white.setStroke()
            hex.lineWidth = 5
            hex.stroke()

            // Labels
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: h * 0.035, weight: .heavy),
                .foregroundColor: UIColor.black.withAlphaComponent(0.75),
            ]
            ("TrueAngle sample · 60° / 90° / 45° / 120°" as NSString).draw(at: CGPoint(x: w * 0.04, y: h * 0.04), withAttributes: attrs)
        }
    }
}
