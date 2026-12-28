import AppKit

/// Menu bar glyph: a small comet, echoing the app icon. Hollow while the laser is off
/// (template, follows the menu bar color), solid green while it is on.
enum MenuBarIcon {
    static let off = make(isOn: false)
    static let on = make(isOn: true)

    private static func make(isOn: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            // Readable on both light and dark menu bars.
            let color = isOn ? NSColor(srgbRed: 0, green: 0.76, blue: 0.53, alpha: 1) : .black
            let head = CGPoint(x: 12.3, y: 11.4)
            // Tapered tail along a Bézier curve: out on one side, back on the other.
            let p = [CGPoint(x: 1.5, y: 3), CGPoint(x: 3, y: 10), CGPoint(x: 7, y: 13.5), CGPoint(x: 12, y: 11.5)]
            let sides = (0...40).map { i -> (CGPoint, CGPoint) in
                let t = CGFloat(i) / 40, u = 1 - t
                func point(_ v: KeyPath<CGPoint, CGFloat>) -> CGFloat {
                    u * u * u * p[0][keyPath: v] + 3 * u * u * t * p[1][keyPath: v]
                        + 3 * u * t * t * p[2][keyPath: v] + t * t * t * p[3][keyPath: v]
                }
                func slope(_ v: KeyPath<CGPoint, CGFloat>) -> CGFloat {
                    u * u * (p[1][keyPath: v] - p[0][keyPath: v]) + 2 * u * t * (p[2][keyPath: v] - p[1][keyPath: v])
                        + t * t * (p[3][keyPath: v] - p[2][keyPath: v])
                }
                let x = point(\.x), y = point(\.y), dx = slope(\.x), dy = slope(\.y)
                let r = t * (isOn ? 2.4 : 1.6) / hypot(dx, dy)
                return (CGPoint(x: x - dy * r, y: y + dx * r), CGPoint(x: x + dy * r, y: y - dx * r))
            }
            func circle(_ r: CGFloat) -> CGRect { CGRect(x: head.x - r, y: head.y - r, width: r * 2, height: r * 2) }

            ctx.setFillColor(color.cgColor)
            ctx.addLines(between: sides.map(\.0) + sides.reversed().map(\.1))
            ctx.fillPath()
            if isOn {
                ctx.fillEllipse(in: circle(3.9))
            } else {
                ctx.setBlendMode(.clear)
                ctx.fillEllipse(in: circle(3.7))
                ctx.setBlendMode(.normal)
                ctx.setStrokeColor(color.cgColor)
                ctx.setLineWidth(1.4)
                ctx.strokeEllipse(in: circle(3.1))
            }
            return true
        }
        image.isTemplate = !isOn
        image.accessibilityDescription = isOn ? "LaserPointer, laser on" : "LaserPointer, laser off"
        return image
    }
}
