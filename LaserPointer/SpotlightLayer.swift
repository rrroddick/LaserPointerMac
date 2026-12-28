import AppKit

/// Darkens everything except a soft-edged circle.
///
/// Moving it only changes one position: a pre-baked "hole" image surrounded by four plain
/// rectangles large enough to cover any display. No mask, nothing to rasterize per frame.
final class SpotlightLayer: CALayer {
    private let hole = CALayer()
    private let sides = (0..<4).map { _ in CALayer() }
    private static let reach: CGFloat = 16_000
    private static let holeImage = makeHoleImage()

    override init() {
        super.init()
        hole.contents = Self.holeImage
        hole.contentsGravity = .resize
        addSublayer(hole)
        sides.forEach {
            $0.backgroundColor = .black
            addSublayer($0)
        }
        allowsGroupOpacity = true
    }

    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    func update(diameter: CGFloat, dim: CGFloat) {
        let r = (diameter / 2).rounded(), far = Self.reach
        opacity = Float(dim)
        hole.frame = CGRect(x: -r, y: -r, width: r * 2, height: r * 2)
        sides[0].frame = CGRect(x: -far, y: r, width: far * 2, height: far)          // above
        sides[1].frame = CGRect(x: -far, y: -r - far, width: far * 2, height: far)   // below
        sides[2].frame = CGRect(x: -far, y: -r, width: far - r, height: r * 2)       // left
        sides[3].frame = CGRect(x: r, y: -r, width: far - r, height: r * 2)          // right
    }

    /// Snaps to device pixels: a fractional position would show seams between the pieces.
    func move(to point: CGPoint, scale: CGFloat) {
        position = CGPoint(x: (point.x * scale).rounded() / scale, y: (point.y * scale).rounded() / scale)
    }

    /// Black, transparent in the middle; fully opaque at the border so it meets the rectangles.
    private static func makeHoleImage() -> CGImage? {
        let pixels = 512
        guard let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let steps = 24
        let inner: CGFloat = 0.82
        let locations = [0] + (0...steps).map { inner + (0.99 - inner) * CGFloat($0) / CGFloat(steps) }
        let colors = [CGColor(gray: 0, alpha: 0)] + (0...steps).map { i -> CGColor in
            let t = CGFloat(i) / CGFloat(steps)
            return CGColor(gray: 0, alpha: t * t * (3 - 2 * t))
        }
        guard let gradient = CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: locations) else { return nil }
        let c = CGPoint(x: pixels / 2, y: pixels / 2)
        ctx.drawRadialGradient(gradient, startCenter: c, startRadius: 0, endCenter: c,
                               endRadius: CGFloat(pixels) / 2, options: .drawsAfterEndLocation)
        return ctx.makeImage()
    }
}
