import Observation
import UIKit

/// Holds a still captured with the in-app camera until the Photo tab opens it.
///
/// Used by the Camera tab after Freeze, and by any future in-app shutter, so the
/// Photo tab can show the tilt badge on real captures. Library imports never go
/// through this inbox.
@MainActor
@Observable
final class CameraPhotoHandoff {
    struct Payload {
        let image: UIImage
        let tiltDeviation: Double?
    }

    private(set) var pending: Payload?
    /// Incremented on every delivery so the Photo tab can react even if it already shows an image.
    private(set) var sequence: UInt = 0
    /// When set to `true`, `RootTabView` switches to the Photo tab and clears the flag.
    var shouldSelectPhotoTab = false

    func deliverToPhoto(image: UIImage, tiltDeviation: Double?) {
        pending = Payload(image: image, tiltDeviation: tiltDeviation)
        sequence += 1
        shouldSelectPhotoTab = true
    }

    func consume() -> Payload? {
        let value = pending
        pending = nil
        return value
    }
}
