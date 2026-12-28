import AppKit

/// A freehand stroke in view coordinates: smoothed, speed-sensitive width, soft neon glow.
/// After `finish` it dissolves from its first point to its last.
///
/// The ribbon is split into chunks, so drawing only rebuilds the last one or two and
/// dissolving only those the front is passing through, however long the stroke is.
final class InkStroke {
    struct Style {
        var color: NSColor
        var width: CGFloat
        var opacity: CGFloat
        var glow: Bool
    }

    let layer = CALayer()
    var contentsScale: CGFloat {
        didSet { chunks.forEach { $0.layers.forEach { $0.contentsScale = contentsScale } } }
    }
    private(set) var isFinished = false

    private struct Sample {
        var position: CGPoint
        var time: TimeInterval
        var width: CGFloat      // full width at this point
        var distance: CGFloat   // arc length from the start
    }
    private struct Chunk { var layers: [CAShapeLayer] }

    private static let chunkSize = 16              // segments per chunk
    private static let minDistance: CGFloat = 2
    /// Width multiplier and opacity of each pass, outermost first; the last one is the ink.
    private static let glowPasses: [(width: CGFloat, opacity: Float)] =
        [(4.6, 0.07), (3.5, 0.09), (2.6, 0.13), (1.8, 0.20)]

    private let style: Style
    private let visibleRect: CGRect
    private let passes: [(width: CGFloat, container: CALayer)]
    private var samples: [Sample] = []
    private var chunks: [Chunk] = []
    private var dissolveStart: TimeInterval?
    private var dissolveDuration: TimeInterval = 1
    private var firstLiveChunk = 0

    init(style: Style, start: CGPoint, time: TimeInterval, visibleRect: CGRect, contentsScale: CGFloat) {
        self.style = style
        self.visibleRect = visibleRect
        self.contentsScale = contentsScale
        // Chunks are opaque inside a translucent group: where they overlap nothing darkens.
        let all = (style.glow ? Self.glowPasses : []) + [(1, 1)]
        passes = all.map { pass in
            let container = CALayer()
            container.allowsGroupOpacity = true
            container.opacity = pass.opacity * Float(style.opacity)
            return (pass.width, container)
        }
        passes.forEach { layer.addSublayer($0.container) }
        samples.append(Sample(position: start, time: time, width: style.width, distance: 0))
    }

    // MARK: - Drawing

    func add(_ point: CGPoint, time: TimeInterval) {
        guard !isFinished, let last = samples.last else { return }
        let step = hypot(point.x - last.position.x, point.y - last.position.y)
        guard step >= Self.minDistance else { return }

        // Like a real pen: slow is bold, fast is thin. Eased, so the width never jumps.
        let speed = step / CGFloat(max(time - last.time, 0.004))
        let t = min(speed / 2600, 1)
        let target = style.width * (1.4 - 0.85 * t * t * (3 - 2 * t))
        let easing = 1 - exp(-step / 40)
        samples.append(Sample(position: point, time: time,
                              width: last.width + (target - last.width) * easing,
                              distance: last.distance + step))
        // The spline looks one point ahead: the previous segment changes too.
        let segment = samples.count - 2
        for chunk in (max(segment - 1, 0) / Self.chunkSize)...(segment / Self.chunkSize) { render(chunk) }
    }

    func finish(duration: TimeInterval) {
        isFinished = true
        dissolveDuration = max(duration, 0.05)
    }

    /// Advances the dissolve. Returns false once nothing is left to show.
    func advance(time: TimeInterval) -> Bool {
        guard isFinished else { return true }
        guard samples.count > 1, let length = samples.last?.distance else { return false }
        let start = dissolveStart ?? time
        dissolveStart = start
        let progress = CGFloat((time - start) / dissolveDuration)
        guard progress < 1 else { return false }

        let front = dissolveFront(progress: progress, length: length)
        while firstLiveChunk < chunks.count {
            let range = segments(of: firstLiveChunk)
            if samples[range.lowerBound].distance >= front.head { break }
            // Chunks fully behind the front are gone; the others get thinner.
            if samples[range.upperBound].distance > front.tail { break }
            chunks[firstLiveChunk].layers.forEach { $0.removeFromSuperlayer() }
            firstLiveChunk += 1
        }
        for i in firstLiveChunk..<chunks.count {
            if samples[segments(of: i).lowerBound].distance >= front.head { break }
            render(i, front: front)
        }
        return true
    }

    // MARK: - Geometry

    /// Ink is gone up to `tail`, untouched from `head` on, thinning in between.
    private typealias Front = (tail: CGFloat, head: CGFloat)

    private func dissolveFront(progress: CGFloat, length: CGFloat) -> Front {
        let soft = min(max(length * 0.4, 40), 500)
        let head = progress * (length + soft)
        return (head - soft, head)
    }

    private func segments(of chunk: Int) -> Range<Int> {
        let start = chunk * Self.chunkSize
        return start..<min(start + Self.chunkSize, samples.count - 1)
    }

    private func render(_ index: Int, front: Front? = nil) {
        while chunks.count <= index {
            chunks.append(Chunk(layers: passes.map { pass in
                let shape = CAShapeLayer()
                shape.fillColor = style.color.cgColor
                shape.contentsScale = contentsScale
                pass.container.addSublayer(shape)
                return shape
            }))
        }

        var nodes: [Ribbon.Node] = []
        nodes.reserveCapacity(Self.chunkSize * 4)
        let last = samples.count - 1
        func node(_ position: CGPoint, _ width: CGFloat, _ distance: CGFloat) -> Ribbon.Node {
            var scale = 0.35 + 0.65 * min(distance / max(style.width * 5, 12), 1)   // pointed start
            if let front {
                let t = min(max((distance - front.tail) / (front.head - front.tail), 0), 1)
                scale *= t * t * (3 - 2 * t)
            }
            return Ribbon.Node(position: position, radius: width / 2 * scale)
        }
        for i in segments(of: index) {
            let a = samples[i], b = samples[i + 1]
            let before = samples[max(i - 1, 0)].position, after = samples[min(i + 2, last)].position
            let steps = min(max(Int((b.distance - a.distance) / 5), 1), 12)
            for k in 0..<steps {
                let t = CGFloat(k) / CGFloat(steps)
                nodes.append(node(Ribbon.spline(before, a.position, b.position, after, t),
                                  a.width + (b.width - a.width) * t,
                                  a.distance + (b.distance - a.distance) * t))
            }
        }
        let end = samples[segments(of: index).upperBound]
        nodes.append(node(end.position, end.width, end.distance))

        // Other screens keep the points but have nothing to rasterize.
        let margin = style.width * 4
        let box = nodes.dropFirst().reduce(CGRect(origin: nodes[0].position, size: .zero)) {
            $0.union(CGRect(origin: $1.position, size: .zero))
        }
        let visible = box.insetBy(dx: -margin, dy: -margin).intersects(visibleRect)
        for (shape, pass) in zip(chunks[index].layers, passes) {
            shape.path = visible ? Ribbon.path(nodes, widthScale: pass.width) : nil
        }
    }
}

// MARK: - Ribbon

/// Variable-width ribbon outlines, shared by the comet trail and the ink.
enum Ribbon {
    struct Node {
        var position: CGPoint
        var radius: CGFloat
    }

    /// Catmull-Rom between `p1` and `p2`.
    static func spline(_ p0: CGPoint, _ p1: CGPoint, _ p2: CGPoint, _ p3: CGPoint, _ t: CGFloat) -> CGPoint {
        func axis(_ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat) -> CGFloat {
            0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t
                   + (3 * b - a - 3 * c + d) * t * t * t)
        }
        return CGPoint(x: axis(p0.x, p1.x, p2.x, p3.x), y: axis(p0.y, p1.y, p2.y, p3.y))
    }

    static func path(_ nodes: [Node], widthScale: CGFloat = 1) -> CGPath {
        let path = CGMutablePath()
        func disc(_ c: CGPoint, _ r: CGFloat) {
            guard r > 0.25 else { return }
            path.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
        }

        var previous: (point: CGPoint, radius: CGFloat, dir: CGVector?)?
        for node in nodes {
            let r = node.radius * widthScale, c = node.position
            guard let prev = previous else {
                disc(c, r)
                previous = (c, r, nil)
                continue
            }
            let dx = c.x - prev.point.x, dy = c.y - prev.point.y, len = hypot(dx, dy)
            guard len > 0.01 else { continue }
            let dir = CGVector(dx: dx / len, dy: dy / len)
            if r > 0 || prev.radius > 0 {
                // One quad per segment, always wound the same way: a non-zero fill then
                // never opens holes where the line doubles back on itself.
                let n = CGVector(dx: -dir.dy, dy: dir.dx)
                path.move(to: CGPoint(x: prev.point.x + n.dx * prev.radius, y: prev.point.y + n.dy * prev.radius))
                path.addLine(to: CGPoint(x: prev.point.x - n.dx * prev.radius, y: prev.point.y - n.dy * prev.radius))
                path.addLine(to: CGPoint(x: c.x - n.dx * r, y: c.y - n.dy * r))
                path.addLine(to: CGPoint(x: c.x + n.dx * r, y: c.y + n.dy * r))
                path.closeSubpath()
                // Round joint, only where the notch left by the bend (angle × radius) would show.
                if let d = prev.dir,
                   2 * (1 - (d.dx * dir.dx + d.dy * dir.dy)) * prev.radius * prev.radius > 0.04 {
                    disc(prev.point, prev.radius)
                }
            }
            previous = (c, r, dir)
        }
        if let end = previous { disc(end.point, end.radius) }
        return path
    }
}
