import SwiftUI
import UIKit
import InvoiceCore

/// On-site client signature: ink on the phone screen, plus a printed name and date.
struct SignaturePadView: View {
    @Environment(\.dismiss) private var dismiss
    var printedNameSeed: String
    var seedNormalizedStrokes: [[CGPoint]] = []
    var onSave: (UIImage, String, Date) -> Void

    @State private var strokes: [[CGPoint]] = []
    @State private var current: [CGPoint] = []
    @State private var printedName: String
    @State private var signedAt = Date()
    @State private var size: CGSize = .zero
    @State private var didSeed = false

    init(printedNameSeed: String, seedNormalizedStrokes: [[CGPoint]] = [], onSave: @escaping (UIImage, String, Date) -> Void) {
        self.printedNameSeed = printedNameSeed
        self.seedNormalizedStrokes = seedNormalizedStrokes
        self.onSave = onSave
        _printedName = State(initialValue: printedNameSeed)
    }

    private var hasInk: Bool { !strokes.isEmpty || current.count > 1 }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text("Ask the client to sign with a finger or Apple Pencil.")
                    .font(.subheadline).foregroundStyle(.secondary)
                ZStack {
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color(.systemBackground))
                    RoundedRectangle(cornerRadius: 16)
                        .strokeBorder(Color.secondary.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [6, 4]))
                    if !hasInk {
                        Text("Sign here").foregroundStyle(.tertiary).font(.title3)
                    }
                    SignatureCanvas(strokes: $strokes, current: $current, size: $size)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 220)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
                .onChange(of: size) { _, new in seedIfNeeded(in: new) }
                HStack {
                    Button("Clear") { strokes = []; current = [] }
                        .disabled(!hasInk)
                    Spacer()
                    Text(signedAt, format: .dateTime.year().month().day())
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                TextField("Printed name", text: $printedName)
                    .textContentType(.name)
                    .padding(12)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
                Spacer()
            }
            .padding(20)
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Signature")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .fontWeight(.semibold)
                        .disabled(!hasInk || printedName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func seedIfNeeded(in canvas: CGSize) {
        guard !didSeed, canvas.width > 1, canvas.height > 1, !seedNormalizedStrokes.isEmpty else { return }
        didSeed = true
        strokes = seedNormalizedStrokes.map { stroke in
            stroke.map { CGPoint(x: $0.x * canvas.width, y: $0.y * canvas.height) }
        }
    }

    private func save() {
        let name = printedName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard hasInk, !name.isEmpty, size.width > 0, size.height > 0,
              let image = SignatureCanvas.render(strokes: strokes + (current.isEmpty ? [] : [current]), size: size)
        else { return }
        onSave(image, name, signedAt)
        dismiss()
    }

    /// Normalized (0…1) strokes of a natural “A. Johnson” script, for App Store screenshots.
    static var demoJohnsonStrokes: [[CGPoint]] {
        func cubic(_ p0: CGPoint, _ c1: CGPoint, _ c2: CGPoint, _ p3: CGPoint, steps: Int = 28) -> [CGPoint] {
            (0...steps).map { i in
                let t = CGFloat(i) / CGFloat(steps)
                let u = 1 - t
                let x = u*u*u*p0.x + 3*u*u*t*c1.x + 3*u*t*t*c2.x + t*t*t*p3.x
                let y = u*u*u*p0.y + 3*u*u*t*c1.y + 3*u*t*t*c2.y + t*t*t*p3.y
                return CGPoint(x: x, y: y)
            }
        }
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        // Coordinates in a 0…1 pad, leaving a margin. Reads as “A. Johnson”.
        var a: [CGPoint] = []
        a += cubic(pt(0.07, 0.72), pt(0.10, 0.22), pt(0.16, 0.18), pt(0.20, 0.70))
        a += cubic(pt(0.20, 0.70), pt(0.22, 0.82), pt(0.15, 0.80), pt(0.13, 0.62))
        // crossbar
        let bar = cubic(pt(0.11, 0.52), pt(0.16, 0.48), pt(0.20, 0.50), pt(0.24, 0.50))
        let dot = cubic(pt(0.28, 0.56), pt(0.29, 0.54), pt(0.31, 0.54), pt(0.32, 0.56))
        var johnson: [CGPoint] = []
        // J
        johnson += cubic(pt(0.38, 0.28), pt(0.40, 0.22), pt(0.44, 0.26), pt(0.43, 0.52))
        johnson += cubic(pt(0.43, 0.52), pt(0.43, 0.78), pt(0.34, 0.86), pt(0.31, 0.70))
        // o
        johnson += cubic(pt(0.43, 0.52), pt(0.48, 0.42), pt(0.54, 0.46), pt(0.54, 0.62))
        johnson += cubic(pt(0.54, 0.62), pt(0.54, 0.76), pt(0.46, 0.76), pt(0.45, 0.62))
        johnson += cubic(pt(0.45, 0.62), pt(0.46, 0.52), pt(0.52, 0.54), pt(0.56, 0.60))
        // h
        johnson += cubic(pt(0.56, 0.60), pt(0.57, 0.30), pt(0.58, 0.22), pt(0.58, 0.70))
        johnson += cubic(pt(0.58, 0.48), pt(0.64, 0.40), pt(0.68, 0.50), pt(0.67, 0.68))
        // n
        johnson += cubic(pt(0.67, 0.68), pt(0.68, 0.44), pt(0.74, 0.42), pt(0.76, 0.66))
        // s
        johnson += cubic(pt(0.76, 0.66), pt(0.80, 0.48), pt(0.84, 0.50), pt(0.82, 0.62))
        johnson += cubic(pt(0.82, 0.62), pt(0.80, 0.74), pt(0.86, 0.76), pt(0.88, 0.64))
        // o
        johnson += cubic(pt(0.88, 0.64), pt(0.90, 0.50), pt(0.96, 0.52), pt(0.96, 0.64))
        johnson += cubic(pt(0.96, 0.64), pt(0.96, 0.76), pt(0.90, 0.76), pt(0.89, 0.64))
        // n + trailing flourish
        johnson += cubic(pt(0.89, 0.64), pt(0.90, 0.46), pt(0.97, 0.48), pt(0.99, 0.70))
        return [a, bar, dot, johnson]
    }
}

struct SignatureCanvas: View {
    @Binding var strokes: [[CGPoint]]
    @Binding var current: [CGPoint]
    @Binding var size: CGSize

    private static let lineWidth: CGFloat = 2.8

    var body: some View {
        Canvas { ctx, canvasSize in
            DispatchQueue.main.async { if size != canvasSize { size = canvasSize } }
            for stroke in strokes + [current] {
                let path = Self.smoothPath(stroke)
                ctx.stroke(path, with: .color(.primary),
                           style: StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round, lineJoin: .round))
            }
        }
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { value in
                if let last = current.last, hypot(value.location.x - last.x, value.location.y - last.y) < 0.6 {
                    return
                }
                current.append(value.location)
            }
            .onEnded { _ in
                if current.count > 1 { strokes.append(Self.resample(current)) }
                current = []
            })
    }

    /// Midpoint quadratic smoothing — turns sparse finger samples into a fair curve.
    static func smoothPath(_ points: [CGPoint]) -> Path {
        var path = Path()
        let pts = points
        guard let first = pts.first else { return path }
        if pts.count < 3 {
            path.addLines(between: pts)
            return path
        }
        path.move(to: first)
        for i in 1..<(pts.count - 1) {
            let mid = CGPoint(x: (pts[i].x + pts[i + 1].x) / 2, y: (pts[i].y + pts[i + 1].y) / 2)
            path.addQuadCurve(to: mid, control: pts[i])
        }
        if let last = pts.last { path.addLine(to: last) }
        return path
    }

    static func resample(_ points: [CGPoint], spacing: CGFloat = 1.2) -> [CGPoint] {
        guard points.count >= 2 else { return points }
        var out: [CGPoint] = [points[0]]
        var prev = points[0]
        for point in points.dropFirst() {
            var dx = point.x - prev.x, dy = point.y - prev.y
            var dist = hypot(dx, dy)
            while dist >= spacing {
                let t = spacing / dist
                let next = CGPoint(x: prev.x + dx * t, y: prev.y + dy * t)
                out.append(next)
                prev = next
                dx = point.x - prev.x
                dy = point.y - prev.y
                dist = hypot(dx, dy)
            }
        }
        if let last = points.last, out.last != last { out.append(last) }
        return out
    }

    static func render(strokes: [[CGPoint]], size: CGSize) -> UIImage? {
        guard size.width > 0, size.height > 0 else { return nil }
        let format = UIGraphicsImageRendererFormat.default()
        format.opaque = false
        format.scale = 2
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            UIColor.clear.setFill()
            UIRectFill(CGRect(origin: .zero, size: size))
            UIColor.black.setStroke()
            for stroke in strokes {
                let path = UIBezierPath(cgPath: smoothPath(stroke).cgPath)
                path.lineWidth = lineWidth
                path.lineCapStyle = .round
                path.lineJoinStyle = .round
                path.stroke()
            }
        }
    }
}
