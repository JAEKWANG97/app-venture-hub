import SwiftUI
import TrueAngleCore

/// 2.5x circular magnifier shown 72 pt above the finger while a handle is dragged,
/// so the finger never hides the exact edge being measured.
struct MagnifierLoupeView: View {
    static let magnification: CGFloat = 2.5
    static let verticalOffset: CGFloat = 72
    static let diameter: CGFloat = 120

    let image: UIImage
    /// Handle position in normalized image coordinates.
    let normalizedPoint: Point2D
    /// Current on-screen size of the displayed image (after zoom).
    let displayedSize: CGSize

    var body: some View {
        let w = displayedSize.width * Self.magnification
        let h = displayedSize.height * Self.magnification
        ZStack {
            Image(uiImage: image)
                .resizable()
                .interpolation(.high)
                .frame(width: w, height: h)
                .offset(x: (0.5 - normalizedPoint.x) * w, y: (0.5 - normalizedPoint.y) * h)
                .frame(width: Self.diameter, height: Self.diameter)
                .clipShape(Circle())
            // Crosshair
            Path { p in
                let c = Self.diameter / 2
                p.move(to: CGPoint(x: c - 14, y: c)); p.addLine(to: CGPoint(x: c - 4, y: c))
                p.move(to: CGPoint(x: c + 4, y: c)); p.addLine(to: CGPoint(x: c + 14, y: c))
                p.move(to: CGPoint(x: c, y: c - 14)); p.addLine(to: CGPoint(x: c, y: c - 4))
                p.move(to: CGPoint(x: c, y: c + 4)); p.addLine(to: CGPoint(x: c, y: c + 14))
            }
            .stroke(Color.red, lineWidth: 1.5)
            .frame(width: Self.diameter, height: Self.diameter)
            Circle().stroke(.white, lineWidth: 3)
            Circle().stroke(.black.opacity(0.35), lineWidth: 1).padding(-1.5)
        }
        .frame(width: Self.diameter, height: Self.diameter)
        .shadow(color: .black.opacity(0.35), radius: 6, y: 3)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Where to center the loupe for a finger at `fingerPoint`, kept inside `bounds`.
    static func center(for fingerPoint: CGPoint, in bounds: CGSize) -> CGPoint {
        let r = diameter / 2
        var y = fingerPoint.y - verticalOffset - r
        if y < r { y = fingerPoint.y + verticalOffset + r } // flip below near the top edge
        let x = min(max(r, fingerPoint.x), bounds.width - r)
        return CGPoint(x: x, y: min(max(r, y), bounds.height - r))
    }
}
