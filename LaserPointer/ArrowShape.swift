import AppKit

/// One arrow in view coordinates: tapered body, swept-back head, contrasting outline.
/// Pops in with a spring and fades out; each arrow owns its layers, so a new one can
/// start while the previous is still fading.
final class ArrowShape {
    struct Style {
        var color: NSColor
        var width: CGFloat
        var headSize: CGFloat
        var outline: Bool
    }

    let layer = CALayer()
    var contentsScale: CGFloat {
        didSet { [outlineLayer, bodyLayer].forEach { $0.contentsScale = contentsScale } }
    }

    private let start: CGPoint
    private static let minLength: CGFloat = 8
    private let outlineLayer = CAShapeLayer()
    private let bodyLayer = CAShapeLayer()
    private let style: Style
    private let visibleRect: CGRect
    private var shownAt: TimeInterval?

    init(style: Style, start: CGPoint, visibleRect: CGRect, contentsScale: CGFloat) {
        self.style = style
        self.start = start
        self.visibleRect = visibleRect
        self.contentsScale = contentsScale

        layer.allowsGroupOpacity = true
        bodyLayer.fillColor = style.color.cgColor
        bodyLayer.contentsScale = contentsScale
        if style.outline {
            // White around dark or saturated colors, black around light ones.
            let rgb = style.color.usingColorSpace(.sRGB) ?? style.color
            let luminance = 0.2126 * rgb.redComponent + 0.7152 * rgb.greenComponent + 0.0722 * rgb.blueComponent
            let contrast: NSColor = luminance > 0.7 ? .black : .white
            outlineLayer.fillColor = contrast.cgColor
            outlineLayer.strokeColor = contrast.cgColor
            outlineLayer.lineWidth = 3
            outlineLayer.lineJoin = .round
            outlineLayer.contentsScale = contentsScale
            // Keeps a white outline readable on a white page.
            outlineLayer.shadowColor = NSColor.black.cgColor
            outlineLayer.shadowOpacity = 0.45
            outlineLayer.shadowRadius = 3
            outlineLayer.shadowOffset = .zero
            layer.addSublayer(outlineLayer)
        }
        layer.addSublayer(bodyLayer)
    }

    var isVisible: Bool { bodyLayer.path != nil }

    func update(tip: CGPoint, time: TimeInterval) {
        let length = hypot(tip.x - start.x, tip.y - start.y)
        var path: CGPath?
        if length >= Self.minLength {
            let shown = shownAt ?? time
            shownAt = shown
            path = Self.path(from: start, to: tip, length: length, style: style,
                             thickness: Self.spring(time - shown))
            let margin = style.headSize + style.width * 4
            if let box = path?.boundingBoxOfPath, !box.insetBy(dx: -margin, dy: -margin).intersects(visibleRect) {
                path = nil
            }
        } else {
            shownAt = nil
        }
        bodyLayer.path = path
        outlineLayer.path = path
        outlineLayer.shadowPath = path
    }

    /// 0 → 1 with one visible overshoot, settled after about half a second.
    static func spring(_ t: TimeInterval) -> CGFloat {
        t > 0.7 ? 1 : CGFloat(1 - exp(-9 * t) * cos(15 * t))
    }

    private static func path(from a: CGPoint, to b: CGPoint, length: CGFloat,
                             style: Style, thickness: CGFloat) -> CGPath {
        // Short arrows shrink as a whole instead of being all head.
        let head = max(style.headSize, style.width * 3.5)
        let fit = min(length / (head * 1.8), 1)
        let headLength = head * fit
        let k = fit * thickness
        let headHalf = head * 0.48 * k
        let neckHalf = style.width * 0.62 * k
        let tailHalf = style.width * 0.2 * k
        let neckX = length - headLength * 0.8      // the notch cuts into the head
        let barbX = length - headLength

        let transform = CGAffineTransform(translationX: a.x, y: a.y)
            .rotated(by: atan2(b.y - a.y, b.x - a.x))
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: tailHalf), transform: transform)
        path.addArc(center: .zero, radius: tailHalf, startAngle: .pi / 2, endAngle: .pi * 1.5,
                    clockwise: false, transform: transform)
        path.addLine(to: CGPoint(x: neckX, y: -neckHalf), transform: transform)
        path.addLine(to: CGPoint(x: barbX, y: -headHalf), transform: transform)
        path.addLine(to: CGPoint(x: length, y: 0), transform: transform)
        path.addLine(to: CGPoint(x: barbX, y: headHalf), transform: transform)
        path.addLine(to: CGPoint(x: neckX, y: neckHalf), transform: transform)
        path.closeSubpath()
        return path
    }
}
