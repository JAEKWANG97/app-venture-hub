public enum LightMath {
    /// Daylight example in µmol·m⁻²·s⁻¹/lx (rounded: 0.0185).
    public static let daylightK = 1.0 / 54.0

    public static func ppfd(lux: Double, k: Double) -> Double? {
        guard lux.isFinite, lux >= 0, k.isFinite, k > 0 else {
            return nil
        }
        let value = lux * k
        return value.isFinite ? value : nil
    }

    /// For constant light during the supplied hours, not a measured daily total.
    public static func dli(ppfd: Double, hours: Double) -> Double? {
        guard ppfd.isFinite, ppfd >= 0, hours.isFinite, (0...24).contains(hours) else {
            return nil
        }
        let value = (ppfd * 0.0036) * hours
        return value.isFinite ? value : nil
    }
}
