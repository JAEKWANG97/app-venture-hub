import UIKit
import CounterCore

/// Burns the numbered dots, the counted area and a footer (total · date · memo) into the photo.
enum AnnotatedImageRenderer {
    static func render(image: UIImage, detections: [Detection], roi: Rect?, memo: String, date: Date) -> UIImage {
        let size = image.size
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let footerHeight = max(56, size.height * 0.065)
        let canvas = CGSize(width: size.width, height: size.height + footerHeight)
        return UIGraphicsImageRenderer(size: canvas, format: format).image { ctx in
            let cg = ctx.cgContext
            UIColor.black.setFill()
            cg.fill(CGRect(origin: .zero, size: canvas))
            image.draw(in: CGRect(origin: .zero, size: size))

            if let roi, roi.width < size.width - 1 || roi.height < size.height - 1 {
                let r = CGRect(x: roi.x, y: roi.y, width: roi.width, height: roi.height)
                let path = UIBezierPath(rect: CGRect(origin: .zero, size: size))
                path.append(UIBezierPath(rect: r))
                path.usesEvenOddFillRule = true
                UIColor.black.withAlphaComponent(0.45).setFill()
                path.fill()
                UIColor.white.setStroke()
                let border = UIBezierPath(rect: r)
                border.lineWidth = max(2, size.width / 400)
                border.setLineDash([12, 8], count: 2, phase: 0)
                border.stroke()
            }

            for (i, d) in detections.enumerated() {
                let dot = max(5, min(d.radius * 0.55, size.width / 30))
                let rect = CGRect(x: d.center.x - dot, y: d.center.y - dot, width: dot * 2, height: dot * 2)
                DotStyle.color(for: d).setFill()
                cg.fillEllipse(in: rect)
                UIColor.white.setStroke()
                cg.setLineWidth(max(1, dot * 0.12))
                cg.strokeEllipse(in: rect)
                let label = "\(i + 1)" as NSString
                let fontSize = dot * (i + 1 >= 100 ? 0.78 : 0.95)
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.monospacedDigitSystemFont(ofSize: fontSize, weight: .bold),
                    .foregroundColor: UIColor.white,
                ]
                let ts = label.size(withAttributes: attrs)
                label.draw(at: CGPoint(x: d.center.x - ts.width / 2, y: d.center.y - ts.height / 2), withAttributes: attrs)
            }

            // Footer.
            let footer = CGRect(x: 0, y: size.height, width: size.width, height: footerHeight)
            UIColor(white: 0.08, alpha: 1).setFill()
            cg.fill(footer)
            let dateText = date.formatted(date: .abbreviated, time: .shortened)
            var text = String(localized: "\(detections.count) pcs") + "  ·  " + dateText
            if !memo.isEmpty { text += "  ·  " + memo }
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: footerHeight * 0.38, weight: .semibold),
                .foregroundColor: UIColor.white,
            ]
            (text as NSString).draw(in: footer.insetBy(dx: footerHeight * 0.3, dy: footerHeight * 0.26), withAttributes: attrs)
        }
    }
}

enum DotStyle {
    static let automatic = UIColor(red: 0.0, green: 0.68, blue: 0.42, alpha: 0.92)
    static let uncertain = UIColor(red: 1.0, green: 0.55, blue: 0.0, alpha: 0.95)
    static let manual = UIColor(red: 0.16, green: 0.45, blue: 1.0, alpha: 0.92)

    static func color(for d: Detection) -> UIColor {
        if d.source == .manual { return manual }
        return d.isUncertain ? uncertain : automatic
    }
}
