public enum LightMath {
    /// Example daylight conversion only. This is not a lamp profile.
    public static let daylightLuxPerPPFD = 54.0

    public static func ppfd(lux: Double, luxPerPPFD: Double) -> Double? {
        guard lux.isFinite, lux >= 0, luxPerPPFD.isFinite, luxPerPPFD > 0 else {
            return nil
        }
        let value = lux / luxPerPPFD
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
