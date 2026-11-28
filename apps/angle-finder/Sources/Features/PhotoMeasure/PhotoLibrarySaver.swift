import Photos
import UIKit

/// Saves an image with add-only Photos access (`NSPhotoLibraryAddUsageDescription`).
enum PhotoLibrarySaver {
    enum SaveError: LocalizedError {
        case denied
        var errorDescription: String? {
            String(localized: "TrueAngle needs permission to add photos. You can enable it in Settings.")
        }
    }

    static func save(_ image: UIImage) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { throw SaveError.denied }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.creationRequestForAsset(from: image)
        }
    }
}
