import Foundation

/// Paper size by region: US Letter for the US, Canada, Mexico and the Philippines, A4 elsewhere.
public enum PaperSize: Equatable, Sendable {
    case letter, a4

    public static func forRegion(_ code: String?) -> PaperSize {
        switch code?.uppercased() {
        case "US", "CA", "MX", "PH", "PR", "CL", "CO", "VE", "GT", "CR": return .letter
        default: return .a4
        }
    }

    /// Size in PostScript points (1/72 inch).
    public var points: (width: Double, height: Double) {
        switch self {
        case .letter: return (612, 792)
        case .a4: return (595.28, 841.89)
        }
    }
}

/// Splits line-item rows across PDF pages. The first page has less room (header, client block);
/// the last page must also fit the totals block, otherwise the totals move to a new page.
public enum PDFPagination {
    public static func pages(rowHeights: [Double], firstPageSpace: Double, otherPageSpace: Double,
                             totalsHeight: Double) -> (pages: [Range<Int>], totalsOnNewPage: Bool) {
        precondition(firstPageSpace > 0 && otherPageSpace > 0)
        var pages: [Range<Int>] = []
        var start = 0
        var used = 0.0
        var space = firstPageSpace
        for (i, h) in rowHeights.enumerated() {
            if used + h > space && i > start {
                pages.append(start..<i)
                start = i
                used = 0
                space = otherPageSpace
            }
            used += h
        }
        pages.append(start..<rowHeights.count)
        let totalsOnNewPage = used + totalsHeight > space
        return (pages, totalsOnNewPage)
    }
}

/// Builds the attachment file name, e.g. "INV-0007 Johnson Residence.pdf", safe for Mail/Files.
public enum DocumentFileName {
    public static func make(number: String, clientName: String?, ext: String = "pdf", signed: Bool = false) -> String {
        let bad = CharacterSet(charactersIn: "/\\:?%*|\"<>\n\r\t")
        var name = number
        if let c = clientName?.trimmingCharacters(in: .whitespacesAndNewlines), !c.isEmpty {
            name += " " + c
        }
        if signed { name += " signed" }
        let cleaned = name.components(separatedBy: bad).joined(separator: "-")
        let trimmed = String(cleaned.prefix(80)).trimmingCharacters(in: .whitespaces)
        return (trimmed.isEmpty ? "document" : trimmed) + "." + ext
    }
}
