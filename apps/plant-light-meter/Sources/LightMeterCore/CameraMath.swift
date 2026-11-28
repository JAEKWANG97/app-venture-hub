import Foundation

public enum CameraPermission: Equatable {
    case notDetermined, authorized, denied
}

public enum CameraRoute: Equatable {
    case unavailable, explainAndRequest, manualOnly, capture

    public static func resolve(available: Bool, permission: CameraPermission) -> Self {
        guard available else { return .unavailable }
        switch permission {
        case .notDetermined: return .explainAndRequest
        case .authorized: return .capture
        case .denied: return .manualOnly
        }
    }
}

public struct ExposureSample: Sendable {
    public let time: Double
    public let iso: Double
    public let duration: Double
    public let aperture: Double
    public let exposureOffset: Double
    public let meanLuma: Double
    public let darkFraction: Double
    public let clippedFraction: Double
    public let withinHardwareRange: Bool

    public init(time: Double, iso: Double, duration: Double, aperture: Double,
                exposureOffset: Double, meanLuma: Double, darkFraction: Double,
                clippedFraction: Double, withinHardwareRange: Bool) {
        self.time = time
        self.iso = iso
        self.duration = duration
        self.aperture = aperture
        self.exposureOffset = exposureOffset
        self.meanLuma = meanLuma
        self.darkFraction = darkFraction
        self.clippedFraction = clippedFraction
        self.withinHardwareRange = withinHardwareRange
    }
}

public struct CameraCalibration: Sendable {
    public let setupID: String
    public let version: String
    public let coefficient: Double
    public let qualifiedQ: ClosedRange<Double>

    public init(setupID: String, version: String, coefficient: Double, qualifiedQ: ClosedRange<Double>) {
        self.setupID = setupID
        self.version = version
        self.coefficient = coefficient
        self.qualifiedQ = qualifiedQ
    }
}

public enum CameraEstimate: Equatable, Sendable {
    case waiting
    case rejected
    case relative(q: Double)
    case calibrated(q: Double, lux: Double, profileVersion: String)
}

public enum CameraMath {
    public static func q(iso: Double, duration: Double, aperture: Double) -> Double? {
        guard [iso, duration, aperture].allSatisfy({ $0.isFinite && $0 > 0 }) else { return nil }
        let value = aperture * aperture / (iso * duration)
        return value.isFinite && value > 0 ? value : nil
    }

    public static func ev100(q: Double) -> Double? {
        guard q.isFinite, q > 0 else { return nil }
        return log2(q) + log2(100)
    }

    /// Thresholds are conservative prototype filters, not a device accuracy claim.
    public static func estimate(samples: [ExposureSample], setupID: String,
                                profile: CameraCalibration? = nil) -> CameraEstimate {
        guard samples.count >= 7, let first = samples.first, let last = samples.last,
              last.time - first.time >= 1 else { return .waiting }
        let gaps = zip(samples.dropFirst(), samples).map { pair in pair.0.time - pair.1.time }
        guard last.time - first.time <= 2, gaps.allSatisfy({ (0.000_001...0.35).contains($0) }) else {
            return .rejected
        }
        let values = samples.compactMap { sample -> Double? in
            guard sample.withinHardwareRange,
                  abs(sample.exposureOffset) <= 0.5,
                  (0.08...0.92).contains(sample.meanLuma),
                  (0...0.1).contains(sample.darkFraction),
                  (0...0.03).contains(sample.clippedFraction) else { return nil }
            return q(iso: sample.iso, duration: sample.duration, aperture: sample.aperture)
        }.sorted()
        let lumas = samples.map(\.meanLuma)
        guard values.count == samples.count, let low = values.first, let high = values.last,
              log2(high) - log2(low) <= 0.20,
              let minLuma = lumas.min(), let maxLuma = lumas.max(), maxLuma - minLuma <= 0.10 else {
            return .rejected
        }
        let mid = values.count / 2
        let median = values.count.isMultiple(of: 2) ? values[mid - 1] / 2 + values[mid] / 2 : values[mid]
        guard let profile, !setupID.isEmpty, profile.setupID == setupID, !profile.version.isEmpty,
              profile.qualifiedQ.contains(low), profile.qualifiedQ.contains(high),
              profile.coefficient.isFinite, profile.coefficient > 0 else { return .relative(q: median) }
        let lux = profile.coefficient * median
        return lux.isFinite && lux > 0 ? .calibrated(q: median, lux: lux, profileVersion: profile.version)
            : .relative(q: median)
    }

    public static func relativeRatio(q: Double, baseline: Double) -> Double? {
        guard q.isFinite, q > 0, baseline.isFinite, baseline > 0 else { return nil }
        let ratio = q / baseline
        return ratio.isFinite && ratio > 0 ? ratio : nil
    }
}
