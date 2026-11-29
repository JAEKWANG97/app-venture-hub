import Foundation

/// One line item proposed from a spoken (or typed) transcript. Shown on a review sheet
/// before anything is added to the document.
public struct ParsedLineItem: Equatable, Sendable {
    public var title: String
    public var quantity: Decimal
    public var unit: String
    public var unitPrice: Decimal
    public var taxable: Bool

    public init(title: String, quantity: Decimal = 1, unit: String = "", unitPrice: Decimal = 0, taxable: Bool = true) {
        self.title = title
        self.quantity = quantity
        self.unit = unit
        self.unitPrice = unitPrice
        self.taxable = taxable
    }

    public func makeLine() -> LineItem {
        LineItem(title: title, quantity: quantity, unit: unit, unitPrice: unitPrice, taxable: taxable)
    }
}

/// Turns a spoken transcript into line items. Fully deterministic and side-effect free
/// (no speech APIs), so it runs in `swift test` on Linux.
///
/// Examples:
/// - "water heater install fourteen fifty, labor three hours at one ten"
/// - "faucet replacement $1,450"
/// - "two lots of mulch at eighty five"
/// - "온수기 설치 백오십만 원, 인건비 세 시간에 육만 원"
public enum VoiceLineParser {
    public static func parse(_ transcript: String, currencyCode: String = "USD") -> [ParsedLineItem] {
        let clauses = splitClauses(transcript)
        return clauses.compactMap { parseClause($0, currencyCode: currencyCode) }
    }

    // MARK: - Clauses

    /// Splits on commas, semicolons, newlines, "그리고" / "이랑", and "and" when it is not
    /// inside an English number ("one hundred and ten").
    public static func splitClauses(_ text: String) -> [String] {
        var chunks: [String] = []
        var current = ""
        let tokens = tokenizeWords(text)
        var i = 0
        while i < tokens.count {
            let t = tokens[i]
            let lower = t.lowercased()
            if t == "," || t == ";" || t == "\n" || t == "그리고" || t == "이랑" {
                flush(&chunks, &current)
            } else if lower == "and" || t == "&" {
                if isNumberWord(tokens, i - 1) && isNumberWord(tokens, i + 1) {
                    current += (current.isEmpty ? "" : " ") + t
                } else {
                    flush(&chunks, &current)
                }
            } else {
                current += (current.isEmpty ? "" : " ") + t
            }
            i += 1
        }
        flush(&chunks, &current)
        return chunks
    }

    private static func flush(_ chunks: inout [String], _ current: inout String) {
        let t = current.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty { chunks.append(t) }
        current = ""
    }

    // MARK: - Clause parse

    static func parseClause(_ clause: String, currencyCode: String) -> ParsedLineItem? {
        let tokens = lex(clause)
        guard !tokens.isEmpty else { return nil }

        var titleWords: [String] = []
        var quantity: Decimal?
        var unit = ""
        var unitPrice: Decimal?
        var sawAt = false

        var i = 0
        while i < tokens.count {
            let tok = tokens[i]
            switch tok {
            case .at:
                sawAt = true
                i += 1
            case .unit(let u):
                if unit.isEmpty { unit = canonicalUnit(u) }
                i += 1
            case .number(let n):
                let nextIsUnit = i + 1 < tokens.count && tokens[i + 1].isUnit
                if nextIsUnit || (quantity == nil && unitPrice != nil) {
                    quantity = n
                } else if sawAt || unitPrice == nil {
                    // "at 110" or the last / only number is the unit price — unless a later
                    // number exists after `at`, in which case this might still be qty.
                    if sawAt && unitPrice == nil {
                        unitPrice = n
                    } else if !sawAt && unitPrice == nil {
                        // Look ahead: if another number (optionally after at/unit) exists, this is qty when a unit follows
                        // or when the next non-text token is `at`.
                        if nextIsUnit {
                            quantity = n
                        } else if hasLaterPrice(tokens, after: i) {
                            quantity = n
                        } else {
                            unitPrice = n
                        }
                    } else if quantity == nil {
                        quantity = n
                    } else if unitPrice == nil {
                        unitPrice = n
                    }
                } else if quantity == nil {
                    quantity = n
                }
                i += 1
            case .text(let w):
                titleWords.append(w)
                i += 1
            }
        }

        var title = titleWords.joined(separator: " ").trimmingCharacters(in: .whitespaces)
        title = sanitizeTitle(title)
        guard !title.isEmpty, unitPrice != nil || quantity != nil else { return nil }

        let qty = quantity ?? 1
        var price = unitPrice ?? 0
        var finalUnit = unit
        var taxable = true

        if let preset = matchPreset(title) {
            if title.caseInsensitiveCompare(preset.title) != .orderedSame
                && title.count < preset.title.count + 8 {
                // Keep the spoken wording if it's clearly more specific; otherwise use the preset name.
                if title.lowercased() == preset.title.lowercased() { title = preset.title }
            }
            if title.lowercased() == preset.title.lowercased() { title = preset.title }
            if finalUnit.isEmpty { finalUnit = preset.unit }
            taxable = preset.taxable
            if price == 0, currencyCode == "USD", preset.unitPriceUSD > 0 { price = preset.unitPriceUSD }
        }
        if isUntaxedLabor(title) { taxable = false }
        if finalUnit.isEmpty, qty == 1 { finalUnit = "ea" }

        return ParsedLineItem(title: title.capitalizedIfNeeded, quantity: qty, unit: finalUnit, unitPrice: price, taxable: taxable)
    }

    private static func hasLaterPrice(_ tokens: [Tok], after i: Int) -> Bool {
        var j = i + 1
        while j < tokens.count {
            if case .at = tokens[j] { return true }
            if case .number = tokens[j] { return true }
            if case .unit = tokens[j] { /* still maybe */ }
            j += 1
        }
        return false
    }

    // MARK: - Lexer

    enum Tok: Equatable {
        case text(String)
        case number(Decimal)
        case unit(String)
        case at
        var isUnit: Bool { if case .unit = self { return true } else { return false } }
    }

    /// Lexes a clause into text / number / unit / at tokens, merging English money shorthand
    /// ("fourteen fifty" → 1450, "one ten" → 110) when two number-words sit next to each other.
    static func lex(_ clause: String) -> [Tok] {
        let words = tokenizeWords(clause)
        var toks: [Tok] = []
        var i = 0
        while i < words.count {
            let w = words[i]
            if isAtWord(w) {
                toks.append(.at); i += 1; continue
            }
            if let u = unitValue(w) {
                toks.append(.unit(u)); i += 1; continue
            }
            // "시간에" = unit 시간 + at
            if w.hasSuffix("에"), w.count > 1, let u = unitValue(String(w.dropLast())) {
                toks.append(.unit(u)); toks.append(.at); i += 1; continue
            }
            if w == "시간당" {
                toks.append(.unit("hr")); toks.append(.at); i += 1; continue
            }
            if w == "개당" {
                toks.append(.unit("ea")); toks.append(.at); i += 1; continue
            }
            if let (value, consumed, fromWords) = consumeAmount(words, at: i) {
                // Money shorthand: two adjacent number-words, each 1...99, become first*100+second.
                if fromWords, value > 0, value <= 99, consumed == wordCount(ofNumberStartingAt: i, in: words) {
                    if let (second, consumed2, fromWords2) = consumeAmount(words, at: i + consumed),
                       fromWords2, second >= 0, second <= 99,
                       !isAtWord(words[i + consumed]), unitValue(words[i + consumed]) == nil {
                        let merged = value * 100 + second
                        toks.append(.number(merged))
                        i += consumed + consumed2
                        continue
                    }
                }
                var total = value
                var totalConsumed = consumed
                // "십칠만 오천 원" → 170,000 + 5,000
                if !fromWords, i + consumed < words.count,
                   let (more, extra, moreWords) = consumeAmount(words, at: i + consumed),
                   !moreWords, more > 0, more < 10_000, value >= 10_000 {
                    total += more
                    totalConsumed += extra
                }
                toks.append(.number(total))
                i += totalConsumed
                continue
            }
            toks.append(.text(w))
            i += 1
        }
        return toks
    }

    private static func wordCount(ofNumberStartingAt i: Int, in words: [String]) -> Int {
        // Used only as a sanity check; consumeAmount already returns consumed.
        consumeAmount(words, at: i)?.consumed ?? 1
    }

    private static func isAtWord(_ w: String) -> Bool {
        let s = w.lowercased()
        if s == "시간당" || s == "개당" { return false } // handled as unit+at in the lexer
        return s == "at" || s == "@" || s == "에" || s == "당"
    }

    // MARK: - Amounts

    /// Returns (value, words consumed, parsedFromNumberWords).
    static func consumeAmount(_ words: [String], at i: Int) -> (value: Decimal, consumed: Int, fromWords: Bool)? {
        guard i < words.count else { return nil }
        // Korean hangul amount, possibly with a leading Arabic number ("150만 원").
        if let k = consumeKoreanAmount(words, at: i) { return (k.value, k.consumed, false) }

        // Currency-prefixed or plain digits: $1,450  1,450  14.50  14.5k
        if let d = consumeDigitAmount(words, at: i) { return (d.value, d.consumed, false) }

        if let e = consumeEnglishNumber(words, at: i) {
            var consumed = e.consumed
            var value = e.value
            // Trailing currency words ("dollars", "bucks", "원") eat one more token.
            if i + consumed < words.count, isCurrencyWord(words[i + consumed]) {
                consumed += 1
            }
            // "thousand" already handled. "k" after a number-word is rare; skip.
            return (value, consumed, true)
        }
        return nil
    }

    static func consumeDigitAmount(_ words: [String], at i: Int) -> (value: Decimal, consumed: Int)? {
        var raw = words[i]
        var consumed = 1
        // "$1,450" or "USD1,450" or "₩120000"
        while raw.hasPrefix("$") || raw.hasPrefix("£") || raw.hasPrefix("€") || raw.hasPrefix("₩") || raw.hasPrefix("¥") {
            raw.removeFirst()
        }
        if raw.lowercased().hasPrefix("usd") { raw = String(raw.dropFirst(3)) }
        if raw.isEmpty, i + 1 < words.count {
            // "$ 1,450"
            consumed = 2
            raw = words[i + 1]
        }
        var suffixK = false
        if raw.lowercased().hasSuffix("k"), raw.count > 1 {
            suffixK = true
            raw.removeLast()
        }
        // "1,450원" / "1450dollars"
        var extra = 0
        if let r = raw.range(of: "원"), r.lowerBound > raw.startIndex {
            raw = String(raw[..<r.lowerBound])
        }
        guard let value = Money.parse(raw), raw.contains(where: { $0.isNumber }) else { return nil }
        var result = value
        if suffixK { result *= 1000 }
        // "만" after digits: 150 만 = 1,500,000
        if i + consumed < words.count {
            let next = words[i + consumed]
            if next == "만" || next == "만원" {
                result *= 10_000
                consumed += 1
            } else if isCurrencyWord(next) {
                consumed += 1
            }
        }
        _ = extra
        return (result, consumed)
    }

    private static func isCurrencyWord(_ w: String) -> Bool {
        let s = w.lowercased()
        return s == "dollars" || s == "dollar" || s == "bucks" || s == "buck" || s == "usd"
            || s == "원" || s == "won" || s == "pounds" || s == "pound" || s == "gbp" || s == "euros" || s == "euro"
    }

    // MARK: - English number words

    private static let ones: [String: Int] = [
        "zero": 0, "oh": 0, "a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5,
        "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "eleven": 11, "twelve": 12,
        "thirteen": 13, "fourteen": 14, "fifteen": 15, "sixteen": 16, "seventeen": 17,
        "eighteen": 18, "nineteen": 19,
    ]
    private static let tens: [String: Int] = [
        "twenty": 20, "thirty": 30, "forty": 40, "fifty": 50, "sixty": 60, "seventy": 70,
        "eighty": 80, "ninety": 90,
    ]

    static func consumeEnglishNumber(_ words: [String], at start: Int) -> (value: Decimal, consumed: Int)? {
        var i = start
        var total = 0
        var current = 0
        var consumedAny = false

        func flushScale(_ scale: Int) {
            let n = current == 0 ? 1 : current
            total += n * scale
            current = 0
        }

        while i < words.count {
            var w = words[i].lowercased()
            if w == "and" || w == "&" {
                // Only skip "and" inside a number ("hundred and ten").
                if i + 1 < words.count, isBareNumberWord(words[i + 1]) {
                    i += 1
                    continue
                }
                break
            }
            // hyphenated twenty-two
            w = w.replacingOccurrences(of: "-", with: " ")
            let parts = w.split(separator: " ").map(String.init)
            if parts.count == 2, let t = tens[parts[0]], let o = ones[parts[1]], o < 10 {
                current += t + o
                consumedAny = true
                i += 1
                continue
            }
            if let o = ones[w] {
                // A ones/teen word completes the group unless a scale follows
                // ("one hundred"). "one ten" and "fourteen fifty" stay two numbers.
                current += o
                consumedAny = true
                i += 1
                if i < words.count {
                    let next = words[i].lowercased()
                    if next != "hundred" && next != "thousand" && next != "million"
                        && next != "and" && next != "&" {
                        break
                    }
                }
                continue
            }
            if let t = tens[w] {
                current += t
                consumedAny = true
                i += 1
                // optional ones after a tens word: "twenty two"
                if i < words.count, let o = ones[words[i].lowercased()], o > 0, o < 10 {
                    current += o
                    i += 1
                }
                // A following tens word is a new number ("twenty two fifty").
                if i < words.count {
                    let next = words[i].lowercased()
                    if tens[next] != nil { break }
                    if next != "hundred" && next != "thousand" && next != "million"
                        && next != "and" && next != "&" {
                        break
                    }
                }
                continue
            }
            if w == "hundred" {
                current = (current == 0 ? 1 : current) * 100
                consumedAny = true
                i += 1
                continue
            }
            if w == "thousand" { flushScale(1000); consumedAny = true; i += 1; continue }
            if w == "million" { flushScale(1_000_000); consumedAny = true; i += 1; continue }
            break
        }
        guard consumedAny else { return nil }
        let value = Decimal(total + current)
        return (value, i - start)
    }

    private static func isBareNumberWord(_ w: String) -> Bool {
        let s = w.lowercased()
        return ones[s] != nil || tens[s] != nil || s == "hundred" || s == "thousand" || s == "million"
    }

    private static func isNumberWord(_ tokens: [String], _ i: Int) -> Bool {
        guard tokens.indices.contains(i) else { return false }
        return isBareNumberWord(tokens[i]) || Money.parse(tokens[i]) != nil
    }

    // MARK: - Korean amounts

    private static let sinoDigit: [Character: Int] = [
        "영": 0, "일": 1, "이": 2, "삼": 3, "사": 4, "오": 5, "육": 6, "륙": 6, "칠": 7, "팔": 8, "구": 9,
    ]
    private static let nativeDigit: [String: Int] = [
        "한": 1, "두": 2, "세": 3, "네": 4, "다섯": 5, "여섯": 6, "일곱": 7, "여덟": 8, "아홉": 9,
        "열": 10, "열한": 11, "열두": 12, "열세": 13, "열네": 14,
    ]

    static func consumeKoreanAmount(_ words: [String], at i: Int) -> (value: Decimal, consumed: Int)? {
        // Native counters often stand alone: "세", "두"
        if let n = nativeDigit[words[i]] {
            var consumed = 1
            var value = Decimal(n)
            // "세 시간" — unit is handled by the lexer; here we only return 3.
            // "열두" already in the table.
            return (value, consumed)
        }

        // A word may be "백오십만" or "백오십만원" or "150만" (digits handled elsewhere) or "만원".
        var consumed = 0
        var combined = ""
        var j = i
        // Glue consecutive hangul / digit words, including a trailing 원.
        while j < words.count {
            let w = words[j]
            if w.allSatisfy({ $0.isNumber || $0 == "," || $0 == "." }) && combined.isEmpty {
                break // leading digits alone are consumeDigitAmount's job, unless followed by 만
            }
            if isHangulAmountWord(w) || (combined.isEmpty == false && (w == "원" || w == "만" || w == "만원")) {
                combined += w
                consumed += 1
                j += 1
                if w == "원" || w.hasSuffix("원") { break }
                continue
            }
            break
        }
        // "150만 원": digits already would have been parsed, but "백오십 만 원" is glued above.
        // Also handle a leading Arabic number glued to 만 if consumeDigitAmount didn't take it
        // because the first word is hangul.
        guard consumed > 0, let value = parseKoreanNumeric(combined) else { return nil }
        if i + consumed < words.count, words[i + consumed] == "원" {
            return (value, consumed + 1)
        }
        return (value, consumed)
    }

    private static func isHangulAmountWord(_ w: String) -> Bool {
        if w == "만" || w == "억원" || w == "억" || w == "만원" || w == "원" { return true }
        if nativeDigit[w] != nil { return true }
        return w.contains(where: { sinoDigit[$0] != nil || "십백천만억원".contains($0) })
    }

    /// Parses a Korean numeral like "백오십만", "육만", "이천오백", "150만", "삼십만".
    public static func parseKoreanNumeric(_ raw: String) -> Decimal? {
        var s = raw.replacingOccurrences(of: " ", with: "")
        var multiplier: Decimal = 1
        if s.hasSuffix("원") { s.removeLast() }
        if s.isEmpty { return nil }
        if s.hasSuffix("만") {
            // handled inside the place-value parse; don't strip here
        }
        // Leading Arabic digits + optional 만: "150만"
        if let mixed = parseMixedKorean(s) { return mixed }

        func parseUnderMan(_ slice: String) -> Int? {
            if slice.isEmpty { return 0 }
            var n = 0
            var rest = slice
            func take(_ unit: Character, _ value: Int) {
                guard let idx = rest.firstIndex(of: unit) else { return }
                let head = String(rest[rest.startIndex..<idx])
                let coeff: Int
                if head.isEmpty { coeff = 1 }
                else if head.count == 1, let d = sinoDigit[head.first!] { coeff = d }
                else if let parsed = parseUnderMan(head), parsed > 0 { coeff = parsed }
                else { coeff = 1 }
                n += coeff * value
                rest = String(rest[rest.index(after: idx)...])
            }
            take("천", 1000)
            take("백", 100)
            take("십", 10)
            if !rest.isEmpty {
                if rest.count == 1, let d = sinoDigit[rest.first!] {
                    n += d
                    rest = ""
                } else {
                    return nil
                }
            }
            return rest.isEmpty ? n : nil
        }

        var total: Decimal = 0
        var remainder = s
        if let idx = remainder.firstIndex(of: "억") {
            let head = String(remainder[remainder.startIndex..<idx])
            guard let h = parseUnderMan(head) else { return nil }
            total += Decimal((h == 0 && head.isEmpty) ? 1 : h) * 100_000_000
            remainder = String(remainder[remainder.index(after: idx)...])
        }
        if let idx = remainder.firstIndex(of: "만") {
            let head = String(remainder[remainder.startIndex..<idx])
            guard let h = parseUnderMan(head) else { return nil }
            let coeff = (h == 0 && head.isEmpty) ? 1 : h
            total += Decimal(coeff) * 10_000
            remainder = String(remainder[remainder.index(after: idx)...])
        }
        if !remainder.isEmpty {
            guard let h = parseUnderMan(remainder) else { return nil }
            total += Decimal(h)
        }
        total *= multiplier
        return total == 0 && !s.contains(where: { $0 == "영" }) && s != "영" && !(s.contains("만") || s.contains("억") || s.contains("천") || s.contains("백") || s.contains("십")) ? nil : total
    }

    private static func parseMixedKorean(_ s: String) -> Decimal? {
        // "150만" / "1,500" (the latter is Money.parse)
        if s.hasSuffix("만") {
            let head = String(s.dropLast())
            if let d = Money.parse(head) { return d * 10_000 }
            return nil // hangul+만 is handled by the main parser
        }
        if s.allSatisfy({ $0.isNumber || $0 == "," || $0 == "." }) {
            return Money.parse(s)
        }
        return nil
    }

    // MARK: - Units, titles, presets

    private static let unitMap: [String: String] = [
        "hour": "hr", "hours": "hr", "hr": "hr", "hrs": "hr", "시간": "hr",
        "lot": "lot", "lots": "lot", "식": "lot",
        "each": "ea", "ea": "ea", "unit": "ea", "units": "ea", "개": "ea", "대": "ea",
        "visit": "visit", "visits": "visit", "회": "visit",
        "load": "load", "loads": "load",
        "window": "window", "windows": "window", "창": "window",
        "sqft": "sq ft", "sq": "sq ft", // "sq ft" is two words, see unitValue
        "foot": "sq ft", "feet": "sq ft",
        "cu": "cu yd", "yard": "cu yd", "yards": "cu yd",
    ]

    static func unitValue(_ w: String) -> String? {
        let s = w.lowercased()
        if s == "ft" || s == "feet" || s == "foot" { return nil } // only after "sq"
        return unitMap[s]
    }

    private static func canonicalUnit(_ u: String) -> String { UnitCode.canonical(u) }

    private static let untaxed: [String] = [
        "labor", "labour", "service call", "trip charge", "service call / trip charge",
        "인건비", "출장비", "노무",
    ]

    static func isUntaxedLabor(_ title: String) -> Bool {
        let t = title.lowercased()
        return untaxed.contains(where: { t == $0 || t.hasPrefix($0 + " ") || t.contains("labor") || t.contains("labour") || t.contains("인건비") || t.contains("출장비") })
    }

    static func matchPreset(_ title: String) -> PresetItem? {
        let t = title.lowercased()
        let all = Trade.allCases.flatMap { TradePresets.items(for: $0) }
        if let exact = all.first(where: { $0.title.lowercased() == t }) { return exact }
        // Spoken phrase contains a full preset name ("water heater install fourteen fifty").
        if let hit = all.first(where: { t.contains($0.title.lowercased()) }) { return hit }
        // A short spoken title ("mulch") may be a prefix/suffix of a preset, but not a
        // single generic word like "install" or "repair".
        let words = t.split(separator: " ")
        guard words.count >= 2 || t.count >= 6 else { return nil }
        return all.first(where: { $0.title.lowercased().contains(t) })
    }

    static func sanitizeTitle(_ raw: String) -> String {
        var t = raw
        // Drop leftover glue words.
        for junk in ["of", "a", "an", "the", "plus"] {
            if t.lowercased().hasPrefix(junk + " ") { t = String(t.dropFirst(junk.count + 1)) }
            if t.lowercased().hasSuffix(" " + junk) { t = String(t.dropLast(junk.count + 1)) }
        }
        // "sq" leftover from "sq ft"
        t = t.replacingOccurrences(of: "  ", with: " ")
        return t.trimmingCharacters(in: CharacterSet.whitespaces.union(.punctuationCharacters))
    }

    // MARK: - Tokenize

    /// Splits on whitespace and isolates punctuation, keeping $1,450 as one token.
    static func tokenizeWords(_ text: String) -> [String] {
        var words: [String] = []
        var current = ""
        func push() {
            if !current.isEmpty { words.append(current); current = "" }
        }
        for ch in text.trimmingCharacters(in: .whitespacesAndNewlines) {
            if ch == "\n" {
                push(); words.append("\n")
            } else if ch.isWhitespace {
                push()
            } else if ch == ",", let last = current.last, last.isNumber {
                // Keep thousands separators inside numbers ("$1,450").
                current.append(ch)
            } else if ",;".contains(ch) {
                push(); words.append(String(ch))
            } else if ch == "@" {
                push(); words.append("@")
            } else {
                current.append(ch)
            }
        }
        push()
        return words
    }
}

extension String {
    /// Capitalizes English titles ("water heater install" → "Water heater install") but leaves
    /// Korean (and already-capitalized) text alone.
    var capitalizedIfNeeded: String {
        guard let first = first, first.isASCII, first.isLetter, first.isLowercase else { return self }
        return first.uppercased() + dropFirst()
    }
}
