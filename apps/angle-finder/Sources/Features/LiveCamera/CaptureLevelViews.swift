import SwiftUI
import TrueAngleCore

extension LevelStatus {
    var color: Color {
        switch self {
        case .level: return .green
        case .slight: return .yellow
        case .skewed: return .orange
        }
    }
}

/// Fixed center reticle: four thin arms with a gap at the exact center.
/// Optional short ticks at the inner ends of the horizontal arms make horizon alignment obvious.
struct CenterCrosshair: View {
    var color: Color = .white.opacity(0.55)
    var armLength: CGFloat = 56
    var gap: CGFloat = 8
    var lineWidth: CGFloat = 1
    var showsAlignmentTicks: Bool = false

    var body: some View {
        let span = (armLength + gap) * 2
        Canvas { context, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            var arms = Path()
            arms.move(to: CGPoint(x: c.x, y: c.y - gap - armLength))
            arms.addLine(to: CGPoint(x: c.x, y: c.y - gap))
            arms.move(to: CGPoint(x: c.x, y: c.y + gap))
            arms.addLine(to: CGPoint(x: c.x, y: c.y + gap + armLength))
            arms.move(to: CGPoint(x: c.x - gap - armLength, y: c.y))
            arms.addLine(to: CGPoint(x: c.x - gap, y: c.y))
            arms.move(to: CGPoint(x: c.x + gap, y: c.y))
            arms.addLine(to: CGPoint(x: c.x + gap + armLength, y: c.y))
            context.stroke(arms, with: .color(color), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))

            if showsAlignmentTicks {
                let tick: CGFloat = 6
                var ticks = Path()
                for x in [c.x - gap, c.x + gap] {
                    ticks.move(to: CGPoint(x: x, y: c.y - tick))
                    ticks.addLine(to: CGPoint(x: x, y: c.y + tick))
                }
                context.stroke(ticks, with: .color(color), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            }
        }
        .frame(width: span, height: span)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Full-view live level HUD, centered on a fixed crosshair.
///
/// - Upright: a thin horizon line through the center, counter-rotated with roll and
///   lifted with pitch, against short fixed reference ticks.
/// - Flat (camera aimed down): a bubble inside a circle centered on the same crosshair.
/// Numeric tilt sits just below the reticle. Turns green within ±0.5° of level
/// (latched with hysteresis so it doesn't flicker).
struct CaptureLevelHUD: View {
    let tilt: DeviceTilt
    /// Latched "phone is level" state from `MotionEngine` (enter ≤ 0.5°, leave > 0.8°).
    let isLevel: Bool

    private var color: Color { isLevel ? .green : tilt.status.color }

    var body: some View {
        GeometryReader { geo in
            let radius = min(geo.size.width, geo.size.height) * 0.22
            ZStack {
                CenterCrosshair(
                    color: .white.opacity(0.7),
                    armLength: radius * 0.72,
                    gap: 8,
                    lineWidth: 1.15,
                    showsAlignmentTicks: !tilt.isFlat
                )

                if tilt.isFlat {
                    flatVial(radius: radius)
                } else {
                    horizon(radius: radius)
                }

                Text(verbatim: CaptureLevel.formatDegrees(tilt.total))
                    .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(color)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(.black.opacity(0.4), in: Capsule())
                    .offset(y: radius + 16)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .animation(.easeOut(duration: 0.12), value: isLevel)
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Level indicator"))
        .accessibilityValue(Text(verbatim: CaptureLevel.formatDegrees(tilt.total)))
    }

    private func horizon(radius: CGFloat) -> some View {
        let rotation = CaptureLevelDisplay.horizonRotation(rollError: tilt.rollError)
        let lift = CaptureLevelDisplay.horizonLiftFraction(pitchError: tilt.pitchError) * radius
        Capsule()
            .fill(color.opacity(0.95))
            .frame(width: radius * 2.35, height: 1.5)
            .shadow(color: .black.opacity(0.45), radius: 0.5, y: 0.5)
            .offset(y: -lift)
            .rotationEffect(.degrees(rotation))
    }

    private func flatVial(radius: CGFloat) -> some View {
        let offset = TiltMath.bubbleOffset(roll: tilt.rollError, pitch: tilt.pitchError, fullScaleDegrees: 8)
        ZStack {
            Circle()
                .stroke(.white.opacity(0.4), lineWidth: 1)
                .frame(width: radius * 2, height: radius * 2)
            Circle()
                .stroke(color.opacity(0.55), lineWidth: 1)
                .frame(width: 20, height: 20)
            Circle()
                .fill(color.opacity(0.28))
                .overlay(Circle().stroke(color, lineWidth: 1.5))
                .frame(width: 16, height: 16)
                .offset(x: offset.x * radius * 0.85, y: offset.y * radius * 0.85)
        }
    }
}

/// "Tilt 1.2°" badge for a captured frame. Orange with a warning line when the phone was
/// tilted more than `CaptureLevel.warningThreshold` at capture time.
struct TiltBadge: View {
    /// Total deviation from level (degrees) recorded when the frame was captured.
    let deviation: Double

    var body: some View {
        let warn = CaptureLevel.shouldWarn(deviation: deviation)
        let color: Color = warn ? .orange : (deviation <= CaptureLevel.levelThreshold ? .green : .yellow)
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Image(systemName: warn ? "exclamationmark.triangle.fill" : "level")
                    .foregroundStyle(color)
                Text("Tilt \(CaptureLevel.formatDegrees(deviation))")
                    .monospacedDigit()
                    .foregroundStyle(.white)
            }
            .font(.subheadline.weight(.bold))
            if warn {
                Text("Phone was tilted — angles may be skewed.")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(color.opacity(0.9), lineWidth: 1.5))
        .accessibilityElement(children: .combine)
    }
}
