import SwiftUI
import UIKit
import InvoiceCore

/// On-site client signature: ink on the phone screen, plus a printed name and date.
struct SignaturePadView: View {
    @Environment(\.dismiss) private var dismiss
    var printedNameSeed: String
    var seedStrokes: [[CGPoint]] = []
    var onSave: (UIImage, String, Date) -> Void

    @State private var strokes: [[CGPoint]]
    @State private var current: [CGPoint] = []
    @State private var printedName: String
    @State private var signedAt = Date()
    @State private var size: CGSize = .zero

    init(printedNameSeed: String, seedStrokes: [[CGPoint]] = [], onSave: @escaping (UIImage, String, Date) -> Void) {
        self.printedNameSeed = printedNameSeed
        self.seedStrokes = seedStrokes
        self.onSave = onSave
        _printedName = State(initialValue: printedNameSeed)
        _strokes = State(initialValue: seedStrokes)
    }

    private var hasInk: Bool { !strokes.isEmpty || current.count > 1 }

    /// A readable "A. Johnson" style scribble for App Store screenshots, in a 300×220 pad.
    static var demoStrokes: [[CGPoint]] {
        func pts(_ pairs: [(CGFloat, CGFloat)]) -> [CGPoint] { pairs.map { CGPoint(x: $0.0, y: $0.1) } }
        return [
            pts([(36, 150), (48, 90), (62, 70), (78, 120), (90, 160), (102, 80), (120, 150)]),
            pts([(128, 130), (150, 128)]),
            pts([(170, 150), (190, 70), (210, 155), (230, 80), (250, 150)]),
            pts([(255, 120), (300, 118), (305, 150), (280, 165), (260, 150), (290, 130)]),
        ]
    }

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

    private func save() {
        let name = printedName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard hasInk, !name.isEmpty, size.width > 0, size.height > 0,
              let image = SignatureCanvas.render(strokes: strokes + (current.isEmpty ? [] : [current]), size: size)
        else { return }
        onSave(image, name, signedAt)
        dismiss()
    }
}

struct SignatureCanvas: View {
    @Binding var strokes: [[CGPoint]]
    @Binding var current: [CGPoint]
    @Binding var size: CGSize

    var body: some View {
        Canvas { ctx, canvasSize in
            DispatchQueue.main.async { if size != canvasSize { size = canvasSize } }
            var path = Path()
            for stroke in strokes + [current] {
                guard let first = stroke.first else { continue }
                path.move(to: first)
                for point in stroke.dropFirst() { path.addLine(to: point) }
            }
            ctx.stroke(path, with: .color(.primary), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        }
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { value in current.append(value.location) }
            .onEnded { _ in
                if current.count > 1 { strokes.append(current) }
                current = []
            })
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
            let path = UIBezierPath()
            path.lineWidth = 3
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            for stroke in strokes {
                guard let first = stroke.first else { continue }
                path.move(to: first)
                for point in stroke.dropFirst() { path.addLine(to: point) }
            }
            path.stroke()
        }
    }
}
