import AppKit

// MARK: - Glow

/// Bakes the "real laser" glow: white-hot core, saturated halo, wide soft bloom.
/// The image has a fixed resolution and is scaled by the layer, so changing the
/// laser size never re-renders it. It is shared by all screens.
enum LaserGlow {
    /// Glow layer side, as a multiple of the laser size.
    static let diameterFactor: CGFloat = 3

    private static let pixels = 512
    private static let hdrBoost: Float = 3
    private static var cache: (color: NSColor, hdr: Bool, image: CGImage)?

    static func image(color: NSColor, hdr: Bool) -> CGImage? {
        if let cache, cache.color == color, cache.hdr == hdr { return cache.image }
        guard let image = render(color: color, hdr: hdr) else { return nil }
        cache = (color, hdr, image)
        return image
    }

    private static func render(color: NSColor, hdr: Bool) -> CGImage? {
        guard let rgb = color.usingColorSpace(.sRGB),
              let space = CGColorSpace(name: CGColorSpace.extendedSRGB) else { return nil }
        let base = SIMD3<Float>(Float(rgb.redComponent), Float(rgb.greenComponent), Float(rgb.blueComponent))
        let opacity = Float(rgb.alphaComponent)

        // Radial profile, premultiplied. Values above 1 are HDR highlights.
        let steps = 1024
        let profile: [SIMD4<Float>] = (0...steps).map { i in
            let d = Float(i) / Float(steps)                  // 0 = center, 1 = layer edge
            let s = d * Float(diameterFactor) / 2            // distance in laser sizes
            let core  = exp(-pow(s / 0.13, 2))
            let halo  = 0.92 * exp(-pow(s / 0.34, 2))
            let bloom = 0.38 * exp(-s / 0.38)
            let edge  = pow(1 - d * d, 2)                    // reaches exactly 0 at the edge
            let alpha = (1 - (1 - core) * (1 - halo) * (1 - bloom)) * edge * opacity
            let white = 0.82 * exp(-pow(s / 0.11, 2))
            let boost = hdr ? 1 + (hdrBoost - 1) * max(core, halo * 0.5) : 1
            let c = (base + (SIMD3<Float>(repeating: 1) - base) * white) * alpha * boost
            return SIMD4(c.x, c.y, c.z, alpha)
        }

        var data = [Float](repeating: 0, count: pixels * pixels * 4)
        let center = Float(pixels - 1) / 2
        data.withUnsafeMutableBufferPointer { buffer in
            for y in 0..<pixels {
                for x in 0..<pixels {
                    let dx = Float(x) - center, dy = Float(y) - center
                    let d = (dx * dx + dy * dy).squareRoot() / (Float(pixels) / 2)
                    guard d < 1 else { continue }
                    let p = profile[Int(d * Float(steps))]
                    let o = (y * pixels + x) * 4
                    buffer[o] = p.x; buffer[o + 1] = p.y; buffer[o + 2] = p.z; buffer[o + 3] = p.w
                }
            }
        }

        let bytes = data.withUnsafeBytes { Data($0) }
        guard let provider = CGDataProvider(data: bytes as CFData) else { return nil }
        let info = CGImageAlphaInfo.premultipliedLast.rawValue
            | CGBitmapInfo.floatComponents.rawValue
            | CGBitmapInfo.byteOrder32Little.rawValue
        return CGImage(width: pixels, height: pixels, bitsPerComponent: 32, bitsPerPixel: 128,
                       bytesPerRow: pixels * 16, space: space, bitmapInfo: CGBitmapInfo(rawValue: info),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

// MARK: - Comet Trail

/// Recent cursor positions (screen coordinates) turned into a smooth tapered ribbon.
/// Length follows speed naturally: samples live for a fixed time, not a fixed distance.
struct CometTrail {
    struct Point {
        var position: CGPoint
        /// 1 at the cursor, 0 at the end of the tail.
        var life: CGFloat
    }

    /// The ribbon is drawn as stacked, progressively shorter and thinner layers of the
    /// same translucent color: their overlap yields the fade along and across the tail.
    static let layerCount = 6

    private var samples: [(position: CGPoint, time: TimeInterval)] = []

    var isEmpty: Bool { samples.isEmpty }

    mutating func clear() { samples.removeAll(keepingCapacity: true) }

    /// Advances to `time`; returns the smoothed ribbon, or an empty array when at rest.
    mutating func advance(to position: CGPoint, time: TimeInterval, duration: TimeInterval) -> [Point] {
        if samples.last?.position != position { samples.append((position, time)) }
        samples.removeAll { time - $0.time >= duration }
        guard samples.count > 1 else { return [] }

        func life(_ i: Int) -> CGFloat { CGFloat(1 - (time - samples[i].time) / duration) }
        var points: [Point] = []
        points.reserveCapacity(samples.count * 4)
        let last = samples.count - 1
        for i in 0..<last {
            // Catmull-Rom: rounds off the polygon that fast movements would leave.
            let p0 = samples[max(i - 1, 0)].position, p1 = samples[i].position
            let p2 = samples[i + 1].position, p3 = samples[min(i + 2, last)].position
            let steps = min(max(Int(hypot(p2.x - p1.x, p2.y - p1.y) / 8), 1), 8)
            for k in 0..<steps {
                let t = CGFloat(k) / CGFloat(steps)
                func spline(_ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat) -> CGFloat {
                    0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t
                           + (3 * b - a - 3 * c + d) * t * t * t)
                }
                points.append(Point(position: CGPoint(x: spline(p0.x, p1.x, p2.x, p3.x),
                                                      y: spline(p0.y, p1.y, p2.y, p3.y)),
                                    life: life(i) + (life(i + 1) - life(i)) * t))
            }
        }
        points.append(Point(position: samples[last].position, life: life(last)))
        return points
    }

    /// Outline of ribbon layer `index` (0 = longest and widest), offset by `-origin`.
    static func path(_ points: [Point], layer index: Int, width: CGFloat, origin: CGPoint) -> CGPath {
        let step = CGFloat(index) / CGFloat(layerCount)
        let cutoff = step * 0.75
        let layerWidth = width * (1 - step * 0.8)
        let path = CGMutablePath()

        func radius(_ p: Point) -> CGFloat { max(0, (p.life - cutoff) / (1 - cutoff)) * layerWidth / 2 }
        func local(_ p: Point) -> CGPoint { CGPoint(x: p.position.x - origin.x, y: p.position.y - origin.y) }
        func direction(_ a: CGPoint, _ b: CGPoint) -> CGVector? {
            let dx = b.x - a.x, dy = b.y - a.y, len = hypot(dx, dy)
            return len > 0.01 ? CGVector(dx: dx / len, dy: dy / len) : nil
        }

        var previous: (point: CGPoint, radius: CGFloat, dir: CGVector?)?
        for p in points {
            let r = radius(p), c = local(p)
            guard let prev = previous else { previous = (c, r, nil); continue }
            guard let dir = direction(prev.point, c) else { continue }
            if r > 0 || prev.radius > 0 {
                // One quad per segment, always wound the same way: a non-zero fill then
                // never opens holes where the cursor doubles back on itself.
                let n = CGVector(dx: -dir.dy, dy: dir.dx)
                path.move(to: CGPoint(x: prev.point.x + n.dx * prev.radius, y: prev.point.y + n.dy * prev.radius))
                path.addLine(to: CGPoint(x: prev.point.x - n.dx * prev.radius, y: prev.point.y - n.dy * prev.radius))
                path.addLine(to: CGPoint(x: c.x - n.dx * r, y: c.y - n.dy * r))
                path.addLine(to: CGPoint(x: c.x + n.dx * r, y: c.y + n.dy * r))
                path.closeSubpath()
                // Round joint, only where the bend is large enough to leave a gap.
                if let d = prev.dir, d.dx * dir.dx + d.dy * dir.dy < 0.998, prev.radius > 0.25 {
                    path.addEllipse(in: CGRect(x: prev.point.x - prev.radius, y: prev.point.y - prev.radius,
                                               width: prev.radius * 2, height: prev.radius * 2))
                }
            }
            previous = (c, r, dir)
        }
        if let head = previous, head.radius > 0.25 {
            path.addEllipse(in: CGRect(x: head.point.x - head.radius, y: head.point.y - head.radius,
                                       width: head.radius * 2, height: head.radius * 2))
        }
        return path
    }
}
