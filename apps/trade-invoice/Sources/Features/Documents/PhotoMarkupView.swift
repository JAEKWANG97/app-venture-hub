import SwiftUI
import UIKit
import InvoiceCore

/// Renders `PhotoMark`s in image space. Used by the markup editor (live overlay) and
/// when flattening a marked-up JPEG for the PDF. The original file is never overwritten.
enum PhotoMarkupRenderer {
    /// Aspect-fit rectangle of `image` inside `bounds`.
    static func fittedRect(image: CGSize, in bounds: CGSize) -> CGRect {
        let r = ImageFit.aspectFit(contentWidth: image.width, contentHeight: image.height,
                                   boundsWidth: bounds.width, boundsHeight: bounds.height)
        return CGRect(x: r.x, y: r.y, width: r.width, height: r.height)
    }

    static func composite(original: UIImage, marks: [PhotoMark]) -> UIImage {
        let size = original.size
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = original.scale
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            original.draw(in: CGRect(origin: .zero, size: size))
            draw(marks, in: size, context: ctx.cgContext)
        }
    }

    static func draw(_ marks: [PhotoMark], in imageSize: CGSize, context: CGContext) {
        for mark in marks {
            let color = UIColor(red: mark.red, green: mark.green, blue: mark.blue, alpha: 1)
            let width = max(2, mark.lineWidth * imageSize.width)
            color.setStroke()
            color.setFill()
            context.setStrokeColor(color.cgColor)
            context.setFillColor(color.cgColor)
            context.setLineWidth(width)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            let pts = mark.points.map { CGPoint(x: $0.x * imageSize.width, y: $0.y * imageSize.height) }
            switch mark.kind {
            case .freehand:
                guard let first = pts.first else { break }
                context.beginPath()
                context.move(to: first)
                pts.dropFirst().forEach { context.addLine(to: $0) }
                context.strokePath()
            case .arrow:
                guard pts.count >= 2 else { break }
                let start = pts[0], end = pts[1]
                context.beginPath()
                context.move(to: start)
                context.addLine(to: end)
                context.strokePath()
                drawArrowhead(from: start, to: end, width: width, context: context)
            case .circle:
                guard pts.count >= 2 else { break }
                let c = pts[0], rim = pts[1]
                let r = hypot(rim.x - c.x, rim.y - c.y)
                context.strokeEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
            case .text:
                guard let anchor = pts.first, !mark.text.isEmpty else { break }
                let font = UIFont.systemFont(ofSize: max(16, width * 4.5), weight: .bold)
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: font,
                    .foregroundColor: color,
                    .strokeColor: UIColor.black.withAlphaComponent(0.55),
                    .strokeWidth: -2,
                ]
                let textSize = (mark.text as NSString).size(withAttributes: attrs)
                (mark.text as NSString).draw(at: CGPoint(x: anchor.x, y: anchor.y - textSize.height / 2), withAttributes: attrs)
            }
        }
    }

    private static func drawArrowhead(from start: CGPoint, to end: CGPoint, width: CGFloat, context: CGContext) {
        let dx = end.x - start.x, dy = end.y - start.y
        let length = max(hypot(dx, dy), 1)
        let ux = dx / length, uy = dy / length
        let head = max(14, width * 4)
        let left = CGPoint(x: end.x - ux * head + uy * head * 0.5, y: end.y - uy * head - ux * head * 0.5)
        let right = CGPoint(x: end.x - ux * head - uy * head * 0.5, y: end.y - uy * head + ux * head * 0.5)
        context.beginPath()
        context.move(to: end)
        context.addLine(to: left)
        context.addLine(to: right)
        context.closePath()
        context.fillPath()
    }
}

enum MarkupTool: String, CaseIterable, Identifiable {
    case arrow, circle, freehand, text
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .arrow: return "arrow.up.right"
        case .circle: return "circle"
        case .freehand: return "scribble"
        case .text: return "textformat"
        }
    }
    var label: String {
        switch self {
        case .arrow: return String(localized: "Arrow")
        case .circle: return String(localized: "Circle")
        case .freehand: return String(localized: "Draw")
        case .text: return String(localized: "Text")
        }
    }
}

struct PhotoMarkupView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss

    let original: UIImage
    @State var photo: JobPhoto
    let onSave: (JobPhoto) -> Void

    @State private var marks: [PhotoMark]
    @State private var tool: MarkupTool = .arrow
    @State private var color: Color = Color.brand
    @State private var caption: String
    @State private var draft: PhotoMark?
    @State private var textDraft: String = ""
    @State private var showTextPrompt = false
    @State private var pendingTextPoint: PhotoPoint?

    init(original: UIImage, photo: JobPhoto, onSave: @escaping (JobPhoto) -> Void) {
        self.original = original
        self.photo = photo
        self.onSave = onSave
        _marks = State(initialValue: photo.marks)
        _caption = State(initialValue: photo.caption)
    }

    private let palette: [Color] = [
        Color.brand,
        Color.red,
        Color.yellow,
        Color.white,
        Color.black,
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                canvas
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                TextField("Caption (printed on the PDF)", text: $caption)
                    .textFieldStyle(.roundedBorder)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                toolbar
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Markup Photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.fontWeight(.semibold) }
            }
            .alert("Text label", isPresented: $showTextPrompt) {
                TextField("e.g. Replace valve", text: $textDraft)
                Button("Cancel", role: .cancel) { pendingTextPoint = nil; textDraft = "" }
                Button("Add") { addText() }
            }
        }
    }

    private var canvas: some View {
        GeometryReader { geo in
            let fit = PhotoMarkupRenderer.fittedRect(image: original.size, in: geo.size)
            ZStack {
                Color(.systemGroupedBackground)
                Image(uiImage: original)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: fit.width, height: fit.height)
                    .position(x: fit.midX, y: fit.midY)
                Canvas { ctx, _ in
                    let tmp = UIGraphicsImageRenderer(size: original.size).image { c in
                        PhotoMarkupRenderer.draw(marks + [draft].compactMap { $0 }, in: original.size, context: c.cgContext)
                    }
                    ctx.draw(Image(uiImage: tmp), in: fit)
                }
                .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .gesture(drag(in: fit, canvas: geo.size))
            .onTapGesture { location in
                guard tool == .text, fit.contains(location) else { return }
                pendingTextPoint = normalize(location, in: fit)
                textDraft = ""
                showTextPrompt = true
            }
        }
        .aspectRatio(max(original.size.width, 1) / max(original.size.height, 1), contentMode: .fit)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityLabel(Text("Markup canvas"))
    }

    private var toolbar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 16) {
                ForEach(MarkupTool.allCases) { t in
                    Button {
                        tool = t
                    } label: {
                        VStack(spacing: 2) {
                            Image(systemName: t.symbol).font(.title3)
                            Text(t.label).font(.caption2)
                        }
                        .foregroundStyle(tool == t ? Color.brand : Color.primary)
                        .frame(maxWidth: .infinity)
                    }
                    .accessibilityLabel(Text(t.label))
                }
            }
            HStack {
                ForEach(Array(palette.enumerated()), id: \.offset) { _, c in
                    Button { color = c } label: {
                        Circle().fill(c)
                            .frame(width: 26, height: 26)
                            .overlay(Circle().stroke(Color.primary.opacity(color == c ? 0.9 : 0.2), lineWidth: color == c ? 3 : 1))
                    }
                    .accessibilityLabel(Text("Color"))
                }
                Spacer()
                Button {
                    if !marks.isEmpty { marks.removeLast() }
                } label: { Label("Undo", systemImage: "arrow.uturn.backward") }
                .disabled(marks.isEmpty)
                Button("Clear") { marks = [] }
                    .disabled(marks.isEmpty)
            }
            .padding(.bottom, 8)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .buttonStyle(.borderless)
    }

    private func drag(in fit: CGRect, canvas: CGSize) -> some Gesture {
        DragGesture(minimumDistance: tool == .text ? 1000 : 4)
            .onChanged { value in
                guard tool != .text, fit.contains(value.startLocation) else { return }
                let start = normalize(value.startLocation, in: fit)
                let current = normalize(value.location, in: fit)
                switch tool {
                case .arrow, .circle:
                    draft = PhotoMark(kind: tool == .arrow ? .arrow : .circle, points: [start, current],
                                      red: rgb.0, green: rgb.1, blue: rgb.2)
                case .freehand:
                    if var d = draft, d.kind == .freehand {
                        d.points.append(current)
                        draft = d
                    } else {
                        draft = PhotoMark(kind: .freehand, points: [start, current],
                                          red: rgb.0, green: rgb.1, blue: rgb.2)
                    }
                case .text: break
                }
            }
            .onEnded { _ in
                if let draft { marks.append(draft) }
                draft = nil
            }
    }

    private var rgb: (Double, Double, Double) {
        let ui = UIColor(color)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        return (Double(r), Double(g), Double(b))
    }

    private func normalize(_ point: CGPoint, in fit: CGRect) -> PhotoPoint {
        let x = min(max((point.x - fit.minX) / fit.width, 0), 1)
        let y = min(max((point.y - fit.minY) / fit.height, 0), 1)
        return PhotoPoint(x, y)
    }

    private func addText() {
        defer { pendingTextPoint = nil; textDraft = "" }
        let label = textDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let point = pendingTextPoint, !label.isEmpty else { return }
        marks.append(PhotoMark(kind: .text, points: [point], red: rgb.0, green: rgb.1, blue: rgb.2, text: label))
    }

    private func save() {
        var updated = photo
        updated.caption = caption.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.marks = marks
        let oldMarkup = photo.markedUpFileName
        if marks.isEmpty {
            updated.markedUpFileName = nil
            if let oldMarkup { library.deleteImage(named: oldMarkup) }
        } else {
            let image = PhotoMarkupRenderer.composite(original: original, marks: marks)
            if let name = library.saveImage(image, maxSide: 2000) {
                updated.markedUpFileName = name
                if let oldMarkup, oldMarkup != name { library.deleteImage(named: oldMarkup) }
            }
        }
        onSave(updated)
        dismiss()
    }
}
