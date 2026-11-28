import Foundation

/// A scored circle hypothesis before de-duplication.
public struct CircleCandidate: Equatable, Sendable {
    public var center: Point
    public var radius: Double
    public var score: Double

    public init(center: Point, radius: Double, score: Double) {
        self.center = center
        self.radius = radius
        self.score = score
    }
}

public enum NonMaxSuppression {
    /// Greedy NMS: keeps the best-scoring candidate and drops any other whose centre lies
    /// within `minCenterDistance`. Deterministic for equal scores (ties break by y, then x).
    public static func suppress(_ candidates: [CircleCandidate], minCenterDistance: Double) -> [CircleCandidate] {
        let sorted = candidates.sorted {
            if $0.score != $1.score { return $0.score > $1.score }
            if $0.center.y != $1.center.y { return $0.center.y < $1.center.y }
            return $0.center.x < $1.center.x
        }
        var kept: [CircleCandidate] = []
        let d2 = minCenterDistance * minCenterDistance
        // Uniform grid keeps this ~O(n) for thousands of candidates.
        let cell = max(1, minCenterDistance)
        var grid: [Int: [Int]] = [:]
        func key(_ cx: Int, _ cy: Int) -> Int { cx &* 73_856_093 ^ cy &* 19_349_663 }
        for c in sorted {
            let gx = Int((c.center.x / cell).rounded(.down)), gy = Int((c.center.y / cell).rounded(.down))
            var clash = false
            search: for dy in -1...1 {
                for dx in -1...1 {
                    for idx in grid[key(gx + dx, gy + dy)] ?? [] {
                        let k = kept[idx]
                        let ddx = k.center.x - c.center.x, ddy = k.center.y - c.center.y
                        if ddx * ddx + ddy * ddy < d2 { clash = true; break search }
                    }
                }
            }
            if !clash {
                grid[key(gx, gy), default: []].append(kept.count)
                kept.append(c)
            }
        }
        return kept
    }
}

/// Least-squares-free circle estimate from contour points (e.g. Apple Vision contours):
/// centre = centroid, radius = mean distance, roundness = 1 − (σ / mean).
public enum CircleFit {
    public struct Result: Equatable, Sendable {
        public var center: Point
        public var radius: Double
        /// 1 for a perfect circle, lower for elongated / irregular outlines.
        public var roundness: Double
    }

    public static func fit(_ points: [Point]) -> Result? {
        guard points.count >= 6 else { return nil }
        let n = Double(points.count)
        let cx = points.reduce(0) { $0 + $1.x } / n
        let cy = points.reduce(0) { $0 + $1.y } / n
        let c = Point(x: cx, y: cy)
        let d = points.map { $0.distance(to: c) }
        let mean = d.reduce(0, +) / n
        guard mean > 0.5 else { return nil }
        let variance = d.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / n
        let roundness = max(0, 1 - variance.squareRoot() / mean)
        return Result(center: c, radius: mean, roundness: roundness)
    }
}

/// Numbers detections in reading order: rows top-to-bottom (row height ≈ one radius), then left-to-right.
public enum ReadingOrder {
    public static func sorted(_ detections: [Detection], rowTolerance: Double) -> [Detection] {
        let tol = max(1, rowTolerance)
        let byY = detections.sorted { $0.center.y < $1.center.y }
        var rows: [[Detection]] = []
        var rowY: [Double] = []
        for d in byY {
            if let last = rowY.last, abs(d.center.y - last) <= tol {
                rows[rows.count - 1].append(d)
                let r = rows[rows.count - 1]
                rowY[rowY.count - 1] = r.reduce(0) { $0 + $1.center.y } / Double(r.count)
            } else {
                rows.append([d])
                rowY.append(d.center.y)
            }
        }
        return rows.flatMap { $0.sorted { $0.center.x < $1.center.x } }
    }
}
