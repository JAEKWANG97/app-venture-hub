import Foundation

/// Row-major boolean mask with morphology, connected components, hole filling and an
/// exact Euclidean distance transform.
public struct BinaryMask: Equatable, Sendable {
    public let width: Int
    public let height: Int
    public var bits: [Bool]

    public init(width: Int, height: Int, bits: [Bool]) {
        precondition(bits.count == width * height)
        self.width = width
        self.height = height
        self.bits = bits
    }

    public init(width: Int, height: Int, value: Bool = false) {
        self.init(width: width, height: height, bits: [Bool](repeating: value, count: width * height))
    }

    @inline(__always) public subscript(x: Int, y: Int) -> Bool {
        get { bits[y * width + x] }
        set { bits[y * width + x] = newValue }
    }

    public var trueCount: Int { bits.reduce(0) { $0 + ($1 ? 1 : 0) } }

    /// Pixels within `tolerance` (shade-tolerant redmean distance) of `color`.
    public static func colorSimilarity(_ image: PixelImage, to color: RGB, tolerance: Double) -> BinaryMask {
        var bits = [Bool](repeating: false, count: image.width * image.height)
        let rgba = image.rgba
        for i in 0..<(image.width * image.height) {
            let c = RGB(Double(rgba[i * 4]), Double(rgba[i * 4 + 1]), Double(rgba[i * 4 + 2]))
            bits[i] = c.shadeTolerantDistance(to: color) <= tolerance
        }
        return BinaryMask(width: image.width, height: image.height, bits: bits)
    }

    // MARK: Morphology (3×3 square)

    public func eroded() -> BinaryMask {
        var out = BinaryMask(width: width, height: height)
        for y in 0..<height {
            for x in 0..<width where self[x, y] {
                var all = true
                outer: for dy in -1...1 {
                    for dx in -1...1 {
                        let nx = x + dx, ny = y + dy
                        if nx < 0 || ny < 0 || nx >= width || ny >= height || !self[nx, ny] { all = false; break outer }
                    }
                }
                out[x, y] = all
            }
        }
        return out
    }

    public func dilated() -> BinaryMask {
        var out = BinaryMask(width: width, height: height)
        for y in 0..<height {
            for x in 0..<width where self[x, y] {
                for dy in -1...1 {
                    for dx in -1...1 {
                        let nx = x + dx, ny = y + dy
                        if nx >= 0, ny >= 0, nx < width, ny < height { out[nx, ny] = true }
                    }
                }
            }
        }
        return out
    }

    /// Opening removes isolated specks; closing bridges 1-px cracks.
    public func opened() -> BinaryMask { eroded().dilated() }
    public func closed() -> BinaryMask { dilated().eroded() }

    // MARK: Connected components (4-connectivity)

    public struct Component: Equatable, Sendable {
        public var pixels: [Int]
        public var minX: Int, minY: Int, maxX: Int, maxY: Int
        public var touchesBorder: Bool
        public var area: Int { pixels.count }
        public var boxWidth: Int { maxX - minX + 1 }
        public var boxHeight: Int { maxY - minY + 1 }
        /// Area / bounding-box area (a disc is π/4 ≈ 0.785).
        public var extent: Double { Double(area) / Double(boxWidth * boxHeight) }
    }

    /// Components of pixels whose value equals `value`.
    public func components(of value: Bool) -> [Component] {
        var visited = [Bool](repeating: false, count: width * height)
        var result: [Component] = []
        var stack: [Int] = []
        for start in 0..<(width * height) where bits[start] == value && !visited[start] {
            var comp = Component(pixels: [], minX: .max, minY: .max, maxX: .min, maxY: .min, touchesBorder: false)
            visited[start] = true
            stack.append(start)
            while let p = stack.popLast() {
                let x = p % width, y = p / width
                comp.pixels.append(p)
                comp.minX = min(comp.minX, x); comp.maxX = max(comp.maxX, x)
                comp.minY = min(comp.minY, y); comp.maxY = max(comp.maxY, y)
                if x == 0 || y == 0 || x == width - 1 || y == height - 1 { comp.touchesBorder = true }
                if x > 0 { let q = p - 1; if !visited[q] && bits[q] == value { visited[q] = true; stack.append(q) } }
                if x < width - 1 { let q = p + 1; if !visited[q] && bits[q] == value { visited[q] = true; stack.append(q) } }
                if y > 0 { let q = p - width; if !visited[q] && bits[q] == value { visited[q] = true; stack.append(q) } }
                if y < height - 1 { let q = p + width; if !visited[q] && bits[q] == value { visited[q] = true; stack.append(q) } }
            }
            result.append(comp)
        }
        return result
    }

    /// Fills enclosed holes (false regions not touching the border) accepted by `shouldFill`.
    /// Used for hollow pipe / conduit ends so the bore counts as part of the cross-section,
    /// while the small concave gaps *between* bundled items are left open.
    public func fillingHoles(where shouldFill: (Component) -> Bool) -> BinaryMask {
        var out = self
        for hole in components(of: false) where !hole.touchesBorder && shouldFill(hole) {
            for p in hole.pixels { out.bits[p] = true }
        }
        return out
    }

    // MARK: Distance transform

    /// Exact Euclidean distance (in pixels) from each `true` pixel to the nearest `false`
    /// pixel or the image border (Felzenszwalb & Huttenlocher, separable, O(n)).
    public func distanceTransform() -> [Double] {
        let inf = 1e20
        let w = width, h = height
        // Pad by one pixel of background on every side so the border counts as background.
        let pw = w + 2, ph = h + 2
        var f = [Double](repeating: 0, count: pw * ph)
        for y in 0..<h {
            for x in 0..<w where self[x, y] { f[(y + 1) * pw + (x + 1)] = inf }
        }
        var col = [Double](repeating: 0, count: max(pw, ph))
        var out = [Double](repeating: 0, count: max(pw, ph))
        // Columns
        for x in 0..<pw {
            for y in 0..<ph { col[y] = f[y * pw + x] }
            Self.edt1D(col, count: ph, into: &out)
            for y in 0..<ph { f[y * pw + x] = out[y] }
        }
        // Rows
        for y in 0..<ph {
            for x in 0..<pw { col[x] = f[y * pw + x] }
            Self.edt1D(col, count: pw, into: &out)
            for x in 0..<pw { f[y * pw + x] = out[x] }
        }
        var result = [Double](repeating: 0, count: w * h)
        for y in 0..<h {
            for x in 0..<w { result[y * w + x] = f[(y + 1) * pw + (x + 1)].squareRoot() }
        }
        return result
    }

    private static func edt1D(_ f: [Double], count n: Int, into d: inout [Double]) {
        var v = [Int](repeating: 0, count: n)
        var z = [Double](repeating: 0, count: n + 1)
        var k = 0
        v[0] = 0
        z[0] = -.infinity
        z[1] = .infinity
        if n > 1 {
            for q in 1..<n {
                var s: Double
                repeat {
                    let p = v[k]
                    s = ((f[q] + Double(q * q)) - (f[p] + Double(p * p))) / Double(2 * q - 2 * p)
                    if s <= z[k] { k -= 1 } else { break }
                } while k >= 0
                k += 1
                v[k] = q
                z[k] = s
                z[k + 1] = .infinity
            }
        }
        k = 0
        for q in 0..<n {
            while z[k + 1] < Double(q) { k += 1 }
            let p = v[k]
            d[q] = Double((q - p) * (q - p)) + f[p]
        }
    }
}
