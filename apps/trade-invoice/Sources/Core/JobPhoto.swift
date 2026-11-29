import Foundation

/// A stroke or label drawn on a job-site photo. Points are normalized to the image (0...1)
/// so they survive resizing. The original photo is never overwritten.
public struct PhotoMark: Codable, Identifiable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable { case freehand, arrow, circle, text }

    public var id: UUID
    public var kind: Kind
    /// Arrow: [start, end]. Circle: [center, point-on-circumference]. Freehand: the path. Text: [anchor].
    public var points: [PhotoPoint]
    public var red: Double
    public var green: Double
    public var blue: Double
    /// Stroke width as a fraction of the image width (e.g. 0.008).
    public var lineWidth: Double
    public var text: String

    public init(id: UUID = UUID(), kind: Kind, points: [PhotoPoint], red: Double = 0.93, green: Double = 0.42,
                blue: Double = 0.10, lineWidth: Double = 0.008, text: String = "") {
        self.id = id
        self.kind = kind
        self.points = points
        self.red = red
        self.green = green
        self.blue = blue
        self.lineWidth = lineWidth
        self.text = text
    }
}

public struct PhotoPoint: Codable, Equatable, Sendable {
    public var x: Double
    public var y: Double
    public init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
    public init(x: Double, y: Double) { self.x = x; self.y = y }
}

/// One job-site photo. Markup is stored separately so the original can always be restored.
public struct JobPhoto: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var originalFileName: String
    public var markedUpFileName: String?
    public var caption: String
    public var marks: [PhotoMark]

    public init(id: UUID = UUID(), originalFileName: String, markedUpFileName: String? = nil,
                caption: String = "", marks: [PhotoMark] = []) {
        self.id = id
        self.originalFileName = originalFileName
        self.markedUpFileName = markedUpFileName
        self.caption = caption
        self.marks = marks
    }

    /// The image that should be shown and printed (markup if present, otherwise the original).
    public var displayFileName: String { markedUpFileName ?? originalFileName }

    public var fileNames: [String] {
        [originalFileName, markedUpFileName].compactMap { name in
            guard let name, !name.isEmpty else { return nil }
            return name
        }
    }
}
