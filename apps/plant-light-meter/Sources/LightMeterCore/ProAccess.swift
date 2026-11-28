public enum ProAccess {
    public static let productID = "com.jaekwang.plantlightmeter.pro"

    public static func grantsAccess(productID: String, nonConsumable: Bool, verified: Bool, revoked: Bool) -> Bool {
        productID == Self.productID && nonConsumable && verified && !revoked
    }

    public static func canPurchase(hasPro: Bool, productAvailable: Bool, busy: Bool) -> Bool {
        !hasPro && productAvailable && !busy
    }
}
