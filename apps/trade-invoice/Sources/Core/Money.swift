import Foundation

/// Decimal helpers. All money math is done in `Decimal` (base-10), never `Double`, and every
/// monetary amount that is shown or summed is first rounded to the currency's minor unit.
public enum Money {
    /// Rounds half away from zero ("commercial rounding"), the rule used on invoices and by
    /// US / UK / CA / AU tax authorities for per-invoice tax amounts.
    public static func round(_ value: Decimal, scale: Int) -> Decimal {
        var input = value
        var result = Decimal()
        NSDecimalRound(&result, &input, scale, .plain)
        return result
    }

    /// Rounds to the minor unit of `currencyCode` (2 for USD, 0 for KRW/JPY, 3 for KWD …).
    public static func round(_ value: Decimal, currencyCode: String) -> Decimal {
        round(value, scale: minorUnits(for: currencyCode))
    }

    /// ISO 4217 minor units for the currencies the app offers, defaulting to 2.
    public static func minorUnits(for currencyCode: String) -> Int {
        switch currencyCode.uppercased() {
        case "KRW", "JPY", "VND", "CLP", "ISK", "HUF", "TWD", "UGX", "XAF", "XOF", "PYG": return 0
        case "BHD", "KWD", "OMR", "JOD", "TND", "LYD", "IQD": return 3
        default: return 2
        }
    }

    /// Parses user-typed numbers in either "1,234.50" or "1.234,50" style. Returns nil for junk.
    /// Grouping separators are dropped; the last `.` or `,` followed by 1–3 digits (but not
    /// exactly 3 when another separator of the same kind exists) is treated as the decimal point.
    public static func parse(_ text: String) -> Decimal? {
        var s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        s = s.filter { !"$£€₩¥ \u{00A0}\u{202F}'".contains($0) }
        guard !s.isEmpty else { return nil }
        var negative = false
        if s.hasPrefix("-") { negative = true; s.removeFirst() }
        guard !s.isEmpty, s.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == "." || $0 == ",") }) else { return nil }
        let lastDot = s.lastIndex(of: ".")
        let lastComma = s.lastIndex(of: ",")
        var decimalSep: Character?
        switch (lastDot, lastComma) {
        case let (d?, c?): decimalSep = d > c ? "." : ","
        case (_?, nil):
            decimalSep = s.filter { $0 == "." }.count == 1 ? "." : nil
        case (nil, _?):
            let commas = s.filter { $0 == "," }.count
            let after = s.distance(from: s.index(after: lastComma!), to: s.endIndex)
            // "1,5" or "12,25" → decimal comma; "1,250" or "1,250,000" → grouping.
            decimalSep = (commas == 1 && after != 3) ? "," : nil
        case (nil, nil): decimalSep = nil
        }
        var normalized = ""
        for ch in s {
            if ch.isNumber { normalized.append(ch) }
            else if ch == decimalSep { normalized.append(".") }
        }
        guard !normalized.isEmpty, normalized != "." else { return nil }
        guard let value = Decimal(string: normalized, locale: Locale(identifier: "en_US_POSIX")) else { return nil }
        return negative ? -value : value
    }

    /// Plain machine-readable string with exactly `scale` fraction digits ("1234.50"), used in CSV.
    public static func plainString(_ value: Decimal, scale: Int) -> String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.numberStyle = .decimal
        f.usesGroupingSeparator = false
        f.minimumFractionDigits = scale
        f.maximumFractionDigits = scale
        f.minimumIntegerDigits = 1
        let rounded = round(value, scale: scale)
        return f.string(from: NSDecimalNumber(decimal: rounded == 0 ? 0 : rounded)) ?? "\(rounded)"
    }
}

/// Locale-aware currency formatting ("$1,234.50", "£980.00", "₩120,000", "1 234,50 $ CA").
public struct CurrencyFormatter {
    public let currencyCode: String
    public let locale: Locale
    private let formatter: NumberFormatter

    public init(currencyCode: String, locale: Locale = .current) {
        self.currencyCode = currencyCode
        self.locale = locale
        let f = NumberFormatter()
        f.locale = locale
        f.numberStyle = .currency
        f.currencyCode = currencyCode
        let digits = Money.minorUnits(for: currencyCode)
        f.minimumFractionDigits = digits
        f.maximumFractionDigits = digits
        f.roundingMode = .halfUp
        formatter = f
    }

    public func string(_ value: Decimal) -> String {
        let rounded = Money.round(value, currencyCode: currencyCode)
        return formatter.string(from: NSDecimalNumber(decimal: rounded)) ?? "\(currencyCode) \(rounded)"
    }
}

/// Plain number formatting for quantities and percentages ("2.5", "8.875").
public enum NumberText {
    public static func string(_ value: Decimal, maxFractionDigits: Int = 3, locale: Locale = .current) -> String {
        let f = NumberFormatter()
        f.locale = locale
        f.numberStyle = .decimal
        f.minimumFractionDigits = 0
        f.maximumFractionDigits = maxFractionDigits
        f.roundingMode = .halfUp
        return f.string(from: NSDecimalNumber(decimal: value)) ?? "\(value)"
    }
}
