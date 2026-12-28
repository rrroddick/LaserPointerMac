import SwiftUI

/// Live preview in Settings. Drives the real `OverlayView` with a simulated cursor, so it
/// always shows exactly what ends up on screen.
struct OverlayPreview: NSViewRepresentable {
    enum Subject { case laser, arrow, freehand }
    let subject: Subject

    func makeNSView(context: Context) -> OverlayPreviewView { OverlayPreviewView(subject: subject) }
    func updateNSView(_ view: OverlayPreviewView, context: Context) {}
}

final class OverlayPreviewView: NSView {
    private let subject: OverlayPreview.Subject
    private let overlay = OverlayView(frame: .zero)
    private let paper = CALayer()
    private var trail = CometTrail()
    private var link: CADisplayLink?
    private var startTime: TimeInterval = 0
    private var cycle = -1
    private var isDrawing = false

    init(subject: OverlayPreview.Subject) {
        self.subject = subject
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.cornerRadius = 8
        // Half dark, half light: the look has to work on both.
        layer?.backgroundColor = CGColor(gray: 0.1, alpha: 1)
        paper.backgroundColor = CGColor(gray: 0.97, alpha: 1)
        layer?.addSublayer(paper)
        overlay.spotlightScale = 0.3
        addSubview(overlay)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    override func layout() {
        super.layout()
        overlay.frame = bounds
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        paper.frame = CGRect(x: bounds.midX, y: 0, width: bounds.width / 2, height: bounds.height)
        CATransaction.commit()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        link?.invalidate()   // also breaks the link → self retain
        link = nil
        guard window != nil else { return }
        startTime = CACurrentMediaTime()
        cycle = -1
        overlay.isLaserActive = subject == .laser
        // A view's link pauses by itself while the view isn't visible.
        let newLink = displayLink(target: self, selector: #selector(tick))
        newLink.add(to: .main, forMode: .common)
        link = newLink
    }

    @objc private func tick(_ sender: CADisplayLink) { advance(time: CACurrentMediaTime()) }

    func advance(time: TimeInterval) {
        guard let window, bounds.width > 0 else { return }
        let elapsed = time - startTime
        let period = subject == .laser ? 3.2 : 3.0
        let phase = elapsed.truncatingRemainder(dividingBy: period) / period
        let isNewCycle = Int(elapsed / period) != cycle
        cycle = Int(elapsed / period)

        let position = window.convertPoint(toScreen: convert(point(at: phase), to: nil))
        overlay.mousePosition = position

        switch subject {
        case .laser:
            let settings = SettingsStore.shared
            let hasTrail = settings.laserTrailEnabled && settings.laserType != .spotlight
            overlay.updateTrail(hasTrail
                ? trail.advance(to: position, time: time, duration: settings.laserTrailDuration) : [])
            if isNewCycle, settings.clickRippleEnabled { overlay.addRipple(at: position) }
        case .arrow, .freehand:
            // Draw for the first 60% of the cycle, then show how it disappears.
            let shouldDraw = phase < 0.6
            if shouldDraw != isDrawing {
                isDrawing = shouldDraw
                switch (subject, shouldDraw) {
                case (.arrow, true):  overlay.startArrow(at: position)
                case (.arrow, false): overlay.endArrow()
                case (_, true):       overlay.startFreehandDraw(at: position, time: time)
                case (_, false):      overlay.endFreehandDraw()
                }
            } else if shouldDraw, subject == .freehand {
                overlay.addFreehandPoint(position, time: time)
            }
            overlay.updateArrow(time: time)
            overlay.advanceStrokes(time: time)
        }
    }

    private func point(at phase: Double) -> CGPoint {
        let w = bounds.width, h = bounds.height
        switch subject {
        case .laser, .freehand:
            let u = subject == .laser ? phase : min(phase / 0.6, 1)
            let a = 2 * Double.pi * u
            return CGPoint(x: w / 2 + w * 0.38 * sin(a), y: h / 2 + h * 0.3 * sin(2 * a))
        case .arrow:
            let t = min(phase / 0.3, 1), eased = 1 - pow(1 - t, 3)
            return CGPoint(x: w * (0.15 + 0.7 * eased), y: h * (0.25 + 0.5 * eased))
        }
    }
}
