import SwiftUI
import TrueAngleCore
import UIKit

enum AngleHandle: Hashable, CaseIterable {
    case vertex, armA, armB
}

/// Interactive 3-handle protractor drawn over a camera feed or photo.
///
/// Points live in normalized image space (`measurement`); `mapper` converts to view space.
/// Handles have ≥ 44×44 pt hit targets, arms snap to horizontal/vertical within ±1.5°
/// (computed in isotropic view space), and a dashed guide + "H"/"V" badge show the snap.
struct ProtractorOverlayView: View {
    @Binding var measurement: AngleMeasurement
    let mapper: CoordinateMapper
    let label: String
    var showReflex: Bool = false
    var onDragChanged: (AngleHandle, CGPoint) -> Void = { _, _ in }
    var onDragEnded: (AngleHandle) -> Void = { _ in }

    static let hitTarget: CGFloat = 44
    private static let space = "protractorOverlay"

    @State private var dragOrigin: [AngleHandle: CGPoint] = [:]
    @State private var snapA: SnapAxis?
    @State private var snapB: SnapAxis?
    @State private var selectionFeedback = UISelectionFeedbackGenerator()

    var body: some View {
        let v = point(measurement.vertex)
        let a = point(measurement.armA)
        let b = point(measurement.armB)

        ZStack {
            Canvas { context, _ in
                // Snap guides
                for axis in Set([snapA, snapB].compactMap { $0 }) {
                    var guide = Path()
                    switch axis {
                    case .horizontal:
                        guide.move(to: CGPoint(x: -10_000, y: v.y)); guide.addLine(to: CGPoint(x: 10_000, y: v.y))
                    case .vertical:
                        guide.move(to: CGPoint(x: v.x, y: -10_000)); guide.addLine(to: CGPoint(x: v.x, y: 10_000))
                    }
                    context.stroke(guide, with: .color(.green.opacity(0.8)), style: StrokeStyle(lineWidth: 1, dash: [6, 6]))
                }

                // Arms (halo + line)
                var arms = Path()
                arms.move(to: a); arms.addLine(to: v); arms.addLine(to: b)
                context.stroke(arms, with: .color(.black.opacity(0.5)), style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
                context.stroke(arms, with: .color(.yellow), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))

                // Arc
                let radius = min(hypot(a.x - v.x, a.y - v.y), hypot(b.x - v.x, b.y - v.y)) * 0.32
                if radius > 4 {
                    let start = atan2(a.y - v.y, a.x - v.x)
                    var delta = atan2(b.y - v.y, b.x - v.x) - start
                    while delta > .pi { delta -= 2 * .pi }
                    while delta < -.pi { delta += 2 * .pi }
                    if showReflex { delta = delta > 0 ? delta - 2 * .pi : delta + 2 * .pi }
                    var arc = Path()
                    arc.addArc(center: v, radius: radius, startAngle: .radians(start), endAngle: .radians(start + delta), clockwise: delta < 0)
                    context.stroke(arc, with: .color(.cyan), lineWidth: 2.5)
                }
            }
            .allowsHitTesting(false)

            handle(.armA, at: a, snapped: snapA)
            handle(.armB, at: b, snapped: snapB)
            handle(.vertex, at: v, snapped: nil)

            Text(label)
                .font(.system(.title3, design: .rounded).monospacedDigit().weight(.bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.black.opacity(0.7), in: Capsule())
                .position(x: v.x, y: v.y + 44)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .coordinateSpace(name: Self.space)
        .onAppear { recomputeSnaps() }
    }

    // MARK: - Handles

    private func handle(_ id: AngleHandle, at p: CGPoint, snapped: SnapAxis?) -> some View {
        ZStack {
            Circle()
                .fill(.white)
                .frame(width: id == .vertex ? 22 : 18, height: id == .vertex ? 22 : 18)
                .overlay(Circle().stroke(snapped == nil ? Color.yellow : Color.green, lineWidth: 3))
                .shadow(color: .black.opacity(0.4), radius: 2)
            if let snapped {
                Text(snapped == .horizontal ? "H" : "V")
                    .font(.caption2.weight(.heavy))
                    .foregroundStyle(.black)
                    .padding(3)
                    .background(.green, in: Circle())
                    .offset(x: 16, y: -16)
            }
        }
        .frame(width: Self.hitTarget, height: Self.hitTarget)
        .contentShape(Rectangle())
        .position(p)
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
                .onChanged { value in
                    let origin = dragOrigin[id] ?? p
                    if dragOrigin[id] == nil { dragOrigin[id] = p }
                    let target = CGPoint(x: origin.x + value.translation.width, y: origin.y + value.translation.height)
                    move(id, toView: target)
                    onDragChanged(id, point(pointFor(id)))
                }
                .onEnded { _ in
                    dragOrigin[id] = nil
                    onDragEnded(id)
                }
        )
        .accessibilityElement()
        .accessibilityLabel(Text(accessibilityName(id)))
        .accessibilityValue(Text(label))
    }

    private func accessibilityName(_ id: AngleHandle) -> LocalizedStringKey {
        switch id {
        case .vertex: return "Vertex handle"
        case .armA: return "First arm handle"
        case .armB: return "Second arm handle"
        }
    }

    // MARK: - Geometry

    private func point(_ n: Point2D) -> CGPoint {
        let p = mapper.viewPoint(fromNormalized: n)
        return CGPoint(x: p.x, y: p.y)
    }

    private func pointFor(_ id: AngleHandle) -> Point2D {
        switch id {
        case .vertex: return measurement.vertex
        case .armA: return measurement.armA
        case .armB: return measurement.armB
        }
    }

    private func move(_ id: AngleHandle, toView target: CGPoint) {
        let t = Point2D(x: target.x, y: target.y)
        let previous = (snapA, snapB)
        switch id {
        case .vertex:
            measurement.vertex = mapper.normalizedPoint(fromView: t)
            recomputeSnaps()
        case .armA, .armB:
            let vertexView = mapper.viewPoint(fromNormalized: measurement.vertex)
            let result = AngleMath.snapped(arm: t, around: vertexView)
            let n = mapper.normalizedPoint(fromView: result.point)
            if id == .armA {
                measurement.armA = n
                snapA = result.axis
            } else {
                measurement.armB = n
                snapB = result.axis
            }
        }
        let enteredSnap = (snapA != nil && previous.0 == nil) || (snapB != nil && previous.1 == nil)
        if enteredSnap { selectionFeedback.selectionChanged() }
    }

    private func recomputeSnaps() {
        let v = mapper.viewPoint(fromNormalized: measurement.vertex)
        snapA = AngleMath.snapAxis(vertex: v, arm: mapper.viewPoint(fromNormalized: measurement.armA))
        snapB = AngleMath.snapAxis(vertex: v, arm: mapper.viewPoint(fromNormalized: measurement.armB))
    }
}
