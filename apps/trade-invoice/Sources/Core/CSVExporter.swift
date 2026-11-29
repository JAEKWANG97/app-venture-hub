import Foundation

/// RFC 4180 CSV for spreadsheets / bookkeeping (Pro). Amounts are plain numbers with a `.`
/// decimal point so Excel, Numbers, Google Sheets and QuickBooks imports read them in any locale.
public enum CSVExporter {
    public static let documentHeader = ["Type", "Number", "Status", "Client", "Job", "Issue Date", "Due Date",
                                        "Currency", "Subtotal", "Discount", "Tax", "Total", "Sent Date", "Paid Date"]
    public static let lineHeader = ["Number", "Client", "Item", "Description", "Quantity", "Unit", "Unit Price",
                                    "Taxable", "Line Total", "Currency"]

    public static func documentsCSV(_ library: Library, asOf now: Date, calendar: Calendar = .current) -> String {
        var rows = [documentHeader]
        for d in library.documents {
            let t = d.totals
            let scale = Money.minorUnits(for: d.currencyCode)
            rows.append([
                d.kind == .estimate ? "Estimate" : "Invoice",
                d.number,
                d.effectiveStatus(asOf: now, calendar: calendar).rawValue,
                library.client(d.clientID)?.name ?? "",
                d.title,
                day(d.issueDate, calendar),
                d.dueDate.map { day($0, calendar) } ?? "",
                d.currencyCode,
                Money.plainString(t.subtotal, scale: scale),
                Money.plainString(t.discount, scale: scale),
                Money.plainString(t.taxTotal, scale: scale),
                Money.plainString(t.total, scale: scale),
                d.sentDate.map { day($0, calendar) } ?? "",
                d.paidDate.map { day($0, calendar) } ?? "",
            ])
        }
        return encode(rows)
    }

    public static func lineItemsCSV(_ library: Library) -> String {
        var rows = [lineHeader]
        for d in library.documents {
            let t = d.totals
            let scale = Money.minorUnits(for: d.currencyCode)
            for item in d.items {
                rows.append([
                    d.number,
                    library.client(d.clientID)?.name ?? "",
                    item.title,
                    item.detail,
                    NSDecimalNumber(decimal: item.quantity).description(withLocale: Locale(identifier: "en_US_POSIX")),
                    item.unit,
                    Money.plainString(item.unitPrice, scale: max(scale, 2)),
                    item.taxable ? "yes" : "no",
                    Money.plainString(t.lineTotal(item), scale: scale),
                    d.currencyCode,
                ])
            }
        }
        return encode(rows)
    }

    public static func encode(_ rows: [[String]]) -> String {
        rows.map { $0.map(field).joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
    }

    /// Quotes when needed and neutralises spreadsheet formula injection (=, +, -, @ at the start of text).
    public static func field(_ raw: String) -> String {
        var s = raw
        if let first = s.first, "=+-@\t\r".contains(first), !isPlainNumber(s) {
            s = "'" + s
        }
        if s.contains(",") || s.contains("\"") || s.contains("\n") || s.contains("\r") || s.hasPrefix(" ") || s.hasSuffix(" ") {
            return "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return s
    }

    static func isPlainNumber(_ s: String) -> Bool {
        s.range(of: #"^-?[0-9]+(\.[0-9]+)?$"#, options: .regularExpression) != nil
    }

    static func day(_ date: Date, _ calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}
