import UIKit
import CoreImage
import InvoiceCore

/// Builds a QR code image for Venmo, PayPal and Cash App pay links. Generated on-device
/// with Core Image; nothing is sent to a server.
enum PaymentQR {
    static func image(for method: SavedPaymentMethod, dimension: CGFloat = 240) -> UIImage? {
        guard method.kind.printsQRCode, let url = method.payURL else { return nil }
        return image(from: url.absoluteString, dimension: dimension)
    }

    static func image(from string: String, dimension: CGFloat) -> UIImage? {
        guard let data = string.data(using: .isoLatin1),
              let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(data, forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let output = filter.outputImage else { return nil }
        let scale = max(1, dimension / output.extent.width)
        let scaled = output.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let context = CIContext(options: [.useSoftwareRenderer: true])
        guard let cg = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}
