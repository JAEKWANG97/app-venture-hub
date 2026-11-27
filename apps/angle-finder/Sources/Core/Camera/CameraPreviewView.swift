import AVFoundation
import SwiftUI
import UIKit

/// SwiftUI wrapper around `AVCaptureVideoPreviewLayer`.
struct CameraPreviewView: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewUIView {
        let view = PreviewUIView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        view.backgroundColor = .black
        return view
    }

    func updateUIView(_ uiView: PreviewUIView, context: Context) {
        if uiView.previewLayer.session !== session {
            uiView.previewLayer.session = session
        }
    }

    final class PreviewUIView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer {
            // swiftlint:disable:next force_cast
            layer as! AVCaptureVideoPreviewLayer
        }
    }
}

/// Shown when the camera is denied/restricted or unavailable (Simulator). The protractor
/// overlay still works on top of a grid so every free feature remains testable.
struct CameraUnavailableView: View {
    let state: CameraSessionManager.State
    @Environment(\.openURL) private var openURL

    var body: some View {
        ZStack {
            GridBackground()
            VStack(spacing: 12) {
                Image(systemName: state == .denied ? "camera.badge.ellipsis" : "camera.metering.unknown")
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(state == .denied ? "Camera access is off" : "Camera unavailable")
                    .font(.headline)
                Text(state == .denied
                     ? "Allow camera access in Settings to measure angles live. You can still use the protractor on this grid or measure a photo."
                     : "No camera was found (for example in the Simulator). The protractor still works on this grid.")
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 32)
                if state == .denied {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    } label: {
                        Label("Open Settings", systemImage: "gear")
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .padding(.vertical, 24)
            .padding(.horizontal, 8)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
            .padding(24)
            .allowsHitTesting(state == .denied)
            .frame(maxHeight: .infinity, alignment: .top)
            .padding(.top, 40)
        }
    }
}

/// Engineering-paper style grid used behind the overlay when there is no camera feed.
struct GridBackground: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(white: 0.08)))
            let minor: CGFloat = 20
            var path = Path()
            stride(from: 0, through: size.width, by: minor).forEach { x in
                path.move(to: CGPoint(x: x, y: 0)); path.addLine(to: CGPoint(x: x, y: size.height))
            }
            stride(from: 0, through: size.height, by: minor).forEach { y in
                path.move(to: CGPoint(x: 0, y: y)); path.addLine(to: CGPoint(x: size.width, y: y))
            }
            context.stroke(path, with: .color(.white.opacity(0.08)), lineWidth: 0.5)
            var major = Path()
            stride(from: 0, through: size.width, by: minor * 5).forEach { x in
                major.move(to: CGPoint(x: x, y: 0)); major.addLine(to: CGPoint(x: x, y: size.height))
            }
            stride(from: 0, through: size.height, by: minor * 5).forEach { y in
                major.move(to: CGPoint(x: 0, y: y)); major.addLine(to: CGPoint(x: size.width, y: y))
            }
            context.stroke(major, with: .color(.white.opacity(0.18)), lineWidth: 1)
        }
        .ignoresSafeArea()
    }
}
