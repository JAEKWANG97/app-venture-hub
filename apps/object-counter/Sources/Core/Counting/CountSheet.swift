import Foundation

/// Editable detections for one photo: tap to add a missed item or remove a wrong one.
public struct CountSheet: Equatable, Sendable {
    public private(set) var detections: [Detection]
    /// Radius used for manually added dots and for hit-testing.
    public var itemRadius: Double
    public private(set) var autoDetectedCount: Int
    public private(set) var addedCount = 0
    public private(set) var removedCount = 0

    public init(detections: [Detection], itemRadius: Double) {
        self.itemRadius = max(1, itemRadius)
        self.autoDetectedCount = detections.count
        self.detections = ReadingOrder.sorted(detections, rowTolerance: max(1, itemRadius))
    }

    public var count: Int { detections.count }
    public var uncertainCount: Int { detections.filter(\.isUncertain).count }

    public enum TapResult: Equatable, Sendable {
        case added(Detection)
        case removed(Detection)
    }

    /// Removes the nearest dot within ~0.9 × radius of the tap; otherwise adds a manual dot.
    @discardableResult
    public mutating func tap(at p: Point) -> TapResult {
        if let i = hitIndex(at: p) {
            let removed = detections.remove(at: i)
            if removed.source == .manual { addedCount -= 1 } else { removedCount += 1 }
            return .removed(removed)
        }
        let d = Detection(center: p, radius: itemRadius, score: 1, isUncertain: false, source: .manual)
        detections.append(d)
        addedCount += 1
        detections = ReadingOrder.sorted(detections, rowTolerance: itemRadius)
        return .added(d)
    }

    /// Marks an uncertain dot as reviewed (keeps it, clears the highlight).
    public mutating func confirm(id: UUID) {
        guard let i = detections.firstIndex(where: { $0.id == id }) else { return }
        detections[i].isUncertain = false
    }

    /// Removes every uncertain dot at once.
    public mutating func removeAllUncertain() {
        let before = detections.count
        detections.removeAll { $0.isUncertain }
        removedCount += before - detections.count
    }

    public func hitIndex(at p: Point) -> Int? {
        var best: (Int, Double)?
        for (i, d) in detections.enumerated() {
            let dist = d.center.distance(to: p)
            let reach = 0.9 * max(d.radius, itemRadius * 0.6)
            if dist <= reach, best.map({ dist < $0.1 }) ?? true { best = (i, dist) }
        }
        return best?.0
    }

    /// 1-based display numbers in reading order.
    public func number(of id: UUID) -> Int? {
        detections.firstIndex { $0.id == id }.map { $0 + 1 }
    }
}

/// One committed photo in a counting session.
public struct PhotoCount: Equatable, Sendable, Codable, Identifiable {
    public var id: UUID
    public var date: Date
    public var count: Int
    public var autoDetected: Int
    public var added: Int
    public var removed: Int
    public var uncertain: Int
    public var kind: CrossSectionKind
    public var memo: String

    public init(id: UUID = UUID(), date: Date, count: Int, autoDetected: Int, added: Int, removed: Int,
                uncertain: Int, kind: CrossSectionKind, memo: String) {
        self.id = id
        self.date = date
        self.count = count
        self.autoDetected = autoDetected
        self.added = added
        self.removed = removed
        self.uncertain = uncertain
        self.kind = kind
        self.memo = memo
    }

    public init(sheet: CountSheet, date: Date, kind: CrossSectionKind, memo: String) {
        self.init(date: date, count: sheet.count, autoDetected: sheet.autoDetectedCount, added: sheet.addedCount,
                  removed: sheet.removedCount, uncertain: sheet.uncertainCount, kind: kind, memo: memo)
    }
}

/// Cumulative total across several photos (e.g. one delivery checked in batches).
public struct CountSession: Equatable, Sendable, Codable {
    public var title: String
    public var startedAt: Date
    public private(set) var photos: [PhotoCount]

    public init(title: String = "", startedAt: Date, photos: [PhotoCount] = []) {
        self.title = title
        self.startedAt = startedAt
        self.photos = photos
    }

    public var total: Int { photos.reduce(0) { $0 + $1.count } }
    public var totalUncertain: Int { photos.reduce(0) { $0 + $1.uncertain } }
    public var isEmpty: Bool { photos.isEmpty }

    public mutating func append(_ p: PhotoCount) { photos.append(p) }

    public mutating func remove(id: UUID) { photos.removeAll { $0.id == id } }

    public mutating func updateMemo(id: UUID, memo: String) {
        guard let i = photos.firstIndex(where: { $0.id == id }) else { return }
        photos[i].memo = memo
    }

    public mutating func reset(at date: Date) {
        photos = []
        startedAt = date
    }
}
