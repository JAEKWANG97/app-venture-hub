import Foundation

/// RFC 4180 CSV for a counting session (opens in Numbers, Excel, Google Sheets).
public enum CSVExporter {
    public static let header = ["photo", "date", "type", "count", "auto_detected", "added_manually", "removed", "uncertain", "memo"]

    public static func csv(for session: CountSession, timeZone: TimeZone = .current) -> String {
        var lines = [header.joined(separator: ",")]
        for (i, p) in session.photos.enumerated() {
            lines.append([
                String(i + 1),
                timestamp(p.date, timeZone: timeZone),
                p.kind.rawValue,
                String(p.count),
                String(p.autoDetected),
                String(p.added),
                String(p.removed),
                String(p.uncertain),
                escape(p.memo),
            ].joined(separator: ","))
        }
        lines.append(["TOTAL", timestamp(session.startedAt, timeZone: timeZone), "", String(session.total), "", "", "", String(session.totalUncertain), escape(session.title)].joined(separator: ","))
        return lines.joined(separator: "\r\n") + "\r\n"
    }

    /// ISO-8601 with offset, e.g. `2026-11-29T09:41:00+09:00`.
    public static func timestamp(_ date: Date, timeZone: TimeZone) -> String {
        let f = ISO8601DateFormatter()
        f.timeZone = timeZone
        f.formatOptions = [.withInternetDateTime]
        return f.string(from: date)
    }

    /// Quotes fields containing `,` `"` or line breaks and neutralises spreadsheet formulas.
    public static func escape(_ field: String) -> String {
        var s = field
        if let first = s.first, "=+-@\t\r".contains(first) { s = "'" + s }
        if s.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) {
            s = "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return s
    }

    /// Safe file name such as `count-2026-11-29-0941.csv`.
    public static func fileName(for date: Date, timeZone: TimeZone = .current) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let c = cal.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return String(format: "count-%04d-%02d-%02d-%02d%02d.csv", c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0)
    }
}
