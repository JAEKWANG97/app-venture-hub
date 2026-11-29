import Foundation

/// Stores a `Decimal` as a JSON string ("8.875") so values survive encode/decode exactly on every
/// platform (JSON numbers can be routed through `Double` by some decoders).
@propertyWrapper
public struct DecimalString: Codable, Equatable, Hashable, Sendable {
    public var wrappedValue: Decimal

    public init(wrappedValue: Decimal) { self.wrappedValue = wrappedValue }

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let s = try? c.decode(String.self), let d = Decimal(string: s, locale: Locale(identifier: "en_US_POSIX")) {
            wrappedValue = d
        } else {
            wrappedValue = try c.decode(Decimal.self)
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(NSDecimalNumber(decimal: wrappedValue).description(withLocale: Locale(identifier: "en_US_POSIX")))
    }
}
