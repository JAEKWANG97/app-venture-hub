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

/// Compact live level gauge shown over the camera feed.
///
/// - Held upright: a horizon bar that counter-rotates with the roll and slides with the pitch.
/// - Held flat (camera aimed down): a bubble in a crosshair vial.
/// Turns green within ±0.5° of level (latched with hysteresis so it doesn't flicker).
struct CaptureLevelHUD: View {
    let tilt: DeviceTilt
    /// Latched "level" state from `MotionEngine` (enter ≤ 0.5°, leave > 0.8°).
    let isLevel: Bool

    private static let size: CGFloat = 76
    private var color: Color { isLevel ? .green : tilt.status.color }

    var body: some View {
        VStack(spacing: 6) {
            gauge
            Text(verbatim: CaptureLevel.formatDegrees(tilt.total))
                .font(.system(size: 17, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(color)
                .padding(.horizontal, 10)
                .padding(.vertical, 3)
                .background(.black.opacity(0.55), in: Capsule())
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Level indicator"))
        .accessibilityValue(Text(verbatim: CaptureLevel.formatDegrees(tilt.total)))
    }

    private var gauge: some View {
        let side = Self.size
        return ZStack {
            Circle().fill(.black.opacity(0.45))
            Circle().stroke(color, lineWidth: 3)
            if tilt.isFlat {
                Circle().stroke(.white.opacity(0.6), lineWidth: 1).frame(width: side * 0.26)
                let offset = TiltMath.bubbleOffset(roll: tilt.rollError, pitch: tilt.pitchError, fullScaleDegrees: 5)
                Circle()
                    .fill(color)
                    .frame(width: side * 0.2)
                    .offset(x: offset.x * side * 0.34, y: offset.y * side * 0.34)
            } else {
                // Fixed reference ticks + moving horizon bar.
                HStack {
                    Capsule().fill(.white.opacity(0.6)).frame(width: 8, height: 2)
                    Spacer()
                    Capsule().fill(.white.opacity(0.6)).frame(width: 8, height: 2)
                }
                .padding(.horizontal, 6)
                let rotation = max(-40, min(40, -tilt.rollError * 4))
                let lift = max(-1, min(1, tilt.pitchError / 5)) * side * 0.3
                Capsule()
                    .fill(color)
                    .frame(width: side * 0.72, height: 3)
                    .rotationEffect(.degrees(rotation))
                    .offset(y: -lift)
            }
        }
        .frame(width: side, height: side)
        .animation(.easeOut(duration: 0.12), value: isLevel)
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
