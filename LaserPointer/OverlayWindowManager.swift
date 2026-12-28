import AppKit
import Combine

/// What the overlay and the cursor tracking actually depend on. macOS also posts
/// `didChangeScreenParametersNotification` dozens of times while HDR brightness ramps up:
/// comparing layouts tells those apart from real display changes.
struct ScreenLayout: Equatable {
    private struct Screen: Equatable {
        let frame: CGRect
        let scale: CGFloat
        let refreshRate: Int
        let supportsHDR: Bool
    }
    private let screens: [Screen]

    static var current: ScreenLayout {
        ScreenLayout(screens: NSScreen.screens.map {
            Screen(frame: $0.frame, scale: $0.backingScaleFactor, refreshRate: $0.maximumFramesPerSecond,
                   supportsHDR: $0.maximumPotentialExtendedDynamicRangeColorComponentValue > 1)
        })
    }
}

final class OverlayWindowManager {
    private var windows: [OverlayWindow] = []
    private var layout: ScreenLayout?
    private var isLaserActive = false
    private var mousePosition: CGPoint = .zero
    private var isArrowDrawing = false
    private var arrowStartPoint: CGPoint = .zero
    private var isFreehandDrawing = false
    private var trail = CometTrail()
    private let settings = SettingsStore.shared

    /// Called when the last dissolving stroke has disappeared.
    var onStrokesFinished: (() -> Void)?
    var hasStrokes: Bool { windows.contains { $0.overlayView.hasStrokes } }
    /// Something is moving on its own, even with a still cursor.
    var needsFrames: Bool { isArrowDrawing || isFreehandDrawing || hasStrokes }

    init() {
        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    func setLaserActive(_ active: Bool, position: CGPoint) {
        isLaserActive = active
        mousePosition = position
        trail.clear()
        if active { createWindowsIfNeeded() }
        for window in windows {
            window.overlayView.mousePosition = position
            window.overlayView.isLaserActive = active
            window.overlayView.updateTrail([])
        }
        removeWindowsIfIdle()
    }

    /// Called once per display refresh with the cursor position in screen coordinates.
    func updateFrame(position: CGPoint, time: TimeInterval) {
        mousePosition = position
        var trailPoints: [CometTrail.Point] = []
        if isLaserActive, settings.laserTrailEnabled, settings.laserType != .spotlight,
           !isArrowDrawing, !isFreehandDrawing {
            trailPoints = trail.advance(to: position, time: time, duration: settings.laserTrailDuration)
        } else if !trail.isEmpty {
            trail.clear()
        }
        for window in windows {
            let view = window.overlayView
            view.mousePosition = position
            view.updateTrail(trailPoints)
            view.updateArrow(time: time)
            if isFreehandDrawing { view.addFreehandPoint(position, time: time) }
        }
        if hasStrokes {
            for window in windows { window.overlayView.advanceStrokes(time: time) }
            if !hasStrokes {
                removeWindowsIfIdle()
                onStrokesFinished?()
            }
        }
    }

    func showClick(at position: CGPoint) {
        guard isLaserActive, settings.clickRippleEnabled else { return }
        for window in windows { window.overlayView.addRipple(at: position) }
    }

    func startArrowDraw(from start: CGPoint) {
        isArrowDrawing = true
        arrowStartPoint = start
        for window in windows { window.overlayView.startArrow(at: start) }
    }

    func endArrowDraw() {
        isArrowDrawing = false
        for window in windows { window.overlayView.endArrow() }
    }

    func startFreehandDraw(from samples: [ModifierHold.Sample]) {
        guard let first = samples.first else { return }
        isFreehandDrawing = true
        createWindowsIfNeeded()
        for window in windows {
            window.overlayView.startFreehandDraw(at: first.position, time: first.time)
            for s in samples.dropFirst() { window.overlayView.addFreehandPoint(s.position, time: s.time) }
        }
    }

    func endFreehandDraw() {
        isFreehandDrawing = false
        for window in windows { window.overlayView.endFreehandDraw() }
        removeWindowsIfIdle()
    }

    // MARK: - Windows

    private func createWindowsIfNeeded() {
        guard windows.isEmpty else { return }
        layout = .current
        windows = NSScreen.screens.map { screen in
            let window = OverlayWindow(screen: screen)
            window.orderFrontRegardless()               // window on screen BEFORE setting state
            window.overlayView.mousePosition = mousePosition
            window.overlayView.isLaserActive = isLaserActive
            return window
        }
    }

    /// With the laser off, windows stay only until the last freehand stroke has faded.
    private func removeWindowsIfIdle() {
        guard !isLaserActive, !isFreehandDrawing, !hasStrokes else { return }
        removeWindows()
    }

    private func removeWindows() {
        for window in windows { window.orderOut(nil) }
        windows.removeAll()
    }

    @objc private func screensChanged() {
        guard !windows.isEmpty, layout != .current else { return }
        removeWindows()
        guard isLaserActive || isFreehandDrawing else {
            onStrokesFinished?()
            return
        }
        createWindowsIfNeeded()
        if isArrowDrawing { startArrowDraw(from: arrowStartPoint) }
        if isFreehandDrawing { startFreehandDraw(from: [(mousePosition, CACurrentMediaTime())]) }
    }
}

// MARK: - Overlay Window

final class OverlayWindow: NSPanel {
    let overlayView: OverlayView

    init(screen: NSScreen) {
        let frame = screen.frame
        overlayView = OverlayView(frame: NSRect(origin: .zero, size: frame.size))
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        self.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.overlayWindow)))
        self.isOpaque = false
        self.backgroundColor = .clear
        self.hasShadow = false
        self.ignoresMouseEvents = true
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        self.contentView = overlayView
        self.isMovableByWindowBackground = false
    }
}

// MARK: - Overlay View

final class OverlayView: NSView {

    var isLaserActive: Bool = false {
        didSet { if isLaserActive != oldValue { updateLaserVisibility() } }
    }

    var mousePosition: CGPoint = .zero {
        didSet {
            guard mousePosition != oldValue else { return }
            updatePositions()
        }
    }

    // Every stroke and arrow owns its layers, so a new one can start while older ones
    // are still disappearing.
    private var strokes: [InkStroke] = []
    private var arrow: ArrowShape?
    var hasStrokes: Bool { !strokes.isEmpty }

    private let settings = SettingsStore.shared
    private var cancellables = Set<AnyCancellable>()

    // Dot / Ring rendered by CAShapeLayer.
    private let laserShapeLayer = CAShapeLayer()
    // Glow rendered as a pre-baked CGImage inside a plain CALayer.
    // Using CALayer (not CAGradientLayer) so that transform and opacity
    // animations work reliably on macOS — CAGradientLayer ignores them.
    private let laserGlowLayer  = CALayer()

    private let trailLayers = (0..<CometTrail.layerCount).map { _ in CAShapeLayer() }
    private var isTrailVisible = false
    private var pulsingLayer: CALayer?
    private let spotlightLayer = SpotlightLayer()
    /// Smaller than 1 in the Settings preview, where a real-size spotlight wouldn't fit.
    var spotlightScale: CGFloat = 1

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        setupLayers()
        observeSettings()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    // MARK: - Layer Setup

    private func setupLayers() {
        guard let root = layer else { return }
        root.isOpaque = false

        spotlightLayer.isHidden = true
        root.addSublayer(spotlightLayer)

        for trailLayer in trailLayers {
            trailLayer.isHidden = true
            root.addSublayer(trailLayer)
        }

        laserShapeLayer.isHidden    = true
        laserShapeLayer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        root.addSublayer(laserShapeLayer)

        laserGlowLayer.isHidden       = true
        laserGlowLayer.anchorPoint    = CGPoint(x: 0.5, y: 0.5)
        laserGlowLayer.contentsGravity = .resize
        laserGlowLayer.minificationFilter = .trilinear   // 256 px image, may be shown much smaller
        root.addSublayer(laserGlowLayer)

        updateLaserStyle()
    }

    /// Layers we add ourselves don't inherit the screen's scale: without this, shapes
    /// are rasterized at 1x and look soft on Retina.
    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        updateContentsScale()
        if window != nil { updateLaserStyle() }   // may have moved to a screen without HDR
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateContentsScale()
        if window != nil { updateLaserStyle() }   // HDR support depends on the screen
    }

    private func updateContentsScale() {
        guard let scale = window?.backingScaleFactor else { return }
        noAnimation {
            for shape in trailLayers + [laserShapeLayer] { shape.contentsScale = scale }
            for stroke in strokes { stroke.contentsScale = scale }
            arrow?.contentsScale = scale
        }
    }

    // MARK: - Settings Observation

    private func observeSettings() {
        settings.objectWillChange
            .sink { [weak self] _ in
                DispatchQueue.main.async { self?.updateLaserStyle() }
            }
            .store(in: &cancellables)
    }

    // MARK: - Laser Style & Visibility

    private func updateLaserStyle() {
        let size  = CGFloat(settings.laserSize)
        let color = settings.laserDisplayColor
        let bw    = CGFloat(settings.laserBorderWidth)

        switch settings.laserType {
        case .dot:
            let rect = CGRect(x: 0, y: 0, width: size, height: size)
            noAnimation {
                laserShapeLayer.path        = CGPath(ellipseIn: rect, transform: nil)
                laserShapeLayer.bounds      = rect
                laserShapeLayer.fillColor   = color.cgColor
                laserShapeLayer.strokeColor = nil
                laserShapeLayer.lineWidth   = 0
            }

        case .ring:
            let outerRect = CGRect(x: 0, y: 0, width: size, height: size)
            let inset = bw / 2
            noAnimation {
                laserShapeLayer.path        = CGPath(ellipseIn: outerRect.insetBy(dx: inset, dy: inset), transform: nil)
                laserShapeLayer.bounds      = outerRect
                laserShapeLayer.fillColor   = nil
                laserShapeLayer.strokeColor = color.cgColor
                laserShapeLayer.lineWidth   = bw
            }

        case .glow:
            let screen = window?.screen
            let hdr = settings.laserHDREnabled
                && (screen?.maximumPotentialExtendedDynamicRangeColorComponentValue ?? 1) > 1
            let diameter = size * LaserGlow.diameterFactor
            let image = LaserGlow.image(color: color, hdr: hdr)
            noAnimation {
                laserGlowLayer.wantsExtendedDynamicRangeContent = hdr
                laserGlowLayer.contents = image
                laserGlowLayer.bounds   = CGRect(x: 0, y: 0, width: diameter, height: diameter)
            }

        case .spotlight:
            noAnimation {
                spotlightLayer.update(diameter: CGFloat(settings.spotlightSize) * spotlightScale,
                                      dim: CGFloat(settings.spotlightDim))
            }
        }

        updateTrailStyle(color: color)
        updateLaserVisibility()
    }

    private func updateTrailStyle(color: NSColor) {
        noAnimation {
            for (i, trailLayer) in trailLayers.enumerated() {
                // Inner layers get hotter, echoing the glow's white core.
                let heat = 0.3 * pow(CGFloat(i) / CGFloat(trailLayers.count - 1), 3)
                let hot = color.blended(withFraction: heat, of: .white) ?? color
                trailLayer.fillColor = hot.withAlphaComponent(color.alphaComponent * 0.32).cgColor
            }
        }
    }

    // MARK: - Visibility & Pulse

    private var laserLayer: CALayer {
        switch settings.laserType {
        case .dot, .ring: return laserShapeLayer
        case .glow:       return laserGlowLayer
        case .spotlight:  return spotlightLayer
        }
    }

    private func updateLaserVisibility() {
        let current = laserLayer
        let position = convertScreenToView(mousePosition)
        // Screens the laser doesn't touch have nothing to redraw (0.55: the pulse scales
        // to 1.1). The spotlight darkens every screen.
        let reach = current.bounds.width * 0.55
        let visible = isLaserActive
            && (current === spotlightLayer || bounds.insetBy(dx: -reach, dy: -reach).contains(position))
        noAnimation {
            for candidate in [spotlightLayer, laserShapeLayer, laserGlowLayer] {
                let hidden = candidate !== current || !visible
                if candidate.isHidden != hidden { candidate.isHidden = hidden }
            }
            guard visible else { return }
            if current === spotlightLayer {
                spotlightLayer.move(to: position, scale: window?.backingScaleFactor ?? 2)
            } else {
                current.position = position
            }
        }
        updatePulseAnimation()
    }

    private func updatePulseAnimation() {
        let target: CALayer? = isLaserActive && settings.laserAnimationEnabled
            && settings.laserType != .spotlight ? laserLayer : nil
        // Don't restart a running pulse on unrelated settings changes.
        guard target !== pulsingLayer else { return }
        pulsingLayer = target

        for key in ["pulseScale", "pulseOpacity"] {
            laserShapeLayer.removeAnimation(forKey: key)
            laserGlowLayer.removeAnimation(forKey: key)
        }
        noAnimation {
            laserShapeLayer.transform = CATransform3DIdentity
            laserGlowLayer.transform  = CATransform3DIdentity
            laserShapeLayer.opacity   = 1
            laserGlowLayer.opacity    = 1
        }

        guard let target else { return }

        let halfPeriod = Double.pi / 1.8
        let timing = CAMediaTimingFunction(name: .easeInEaseOut)

        let scaleAnim = CABasicAnimation(keyPath: "transform")
        scaleAnim.fromValue      = NSValue(caTransform3D: CATransform3DScale(CATransform3DIdentity, 0.9, 0.9, 1))
        scaleAnim.toValue        = NSValue(caTransform3D: CATransform3DScale(CATransform3DIdentity, 1.1, 1.1, 1))
        scaleAnim.duration       = halfPeriod
        scaleAnim.autoreverses   = true
        scaleAnim.repeatCount    = .infinity
        scaleAnim.timingFunction = timing

        let opacityAnim = CABasicAnimation(keyPath: "opacity")
        opacityAnim.fromValue      = Float(0.65)
        opacityAnim.toValue        = Float(1.0)
        opacityAnim.duration       = halfPeriod
        opacityAnim.autoreverses   = true
        opacityAnim.repeatCount    = .infinity
        opacityAnim.timingFunction = timing

        target.add(scaleAnim,   forKey: "pulseScale")
        target.add(opacityAnim, forKey: "pulseOpacity")
    }

    // MARK: - Position Updates

    private func updatePositions() {
        guard window != nil else { return }
        updateLaserVisibility()
    }

    /// Ribbon points in screen coordinates; empty hides the trail.
    func updateTrail(_ points: [CometTrail.Point]) {
        let width = max(CGFloat(settings.laserSize) * 0.38, 4)
        var visible = false
        let frame = screenFrame
        if window != nil, let first = points.first {
            var minP = first.position, maxP = first.position
            for p in points {
                minP.x = min(minP.x, p.position.x); minP.y = min(minP.y, p.position.y)
                maxP.x = max(maxP.x, p.position.x); maxP.y = max(maxP.y, p.position.y)
            }
            visible = CGRect(x: minP.x, y: minP.y, width: maxP.x - minP.x, height: maxP.y - minP.y)
                .insetBy(dx: -width, dy: -width).intersects(frame)
        }
        guard visible || isTrailVisible else { return }
        isTrailVisible = visible
        let origin = frame.origin
        noAnimation {
            for (i, trailLayer) in trailLayers.enumerated() {
                trailLayer.isHidden = !visible
                trailLayer.path = visible
                    ? CometTrail.path(points, layer: i, width: width, origin: origin) : nil
            }
        }
    }

    // MARK: - Click

    /// A ring that expands from the click and fades. Removes itself.
    func addRipple(at screenPoint: CGPoint) {
        let radius = min(max(CGFloat(settings.laserSize), 26), 90)
        let center = convertScreenToView(screenPoint)
        guard bounds.insetBy(dx: -radius, dy: -radius).contains(center) else { return }

        let color = settings.laserNSColor
        let ripple = CAShapeLayer()
        ripple.path = CGPath(ellipseIn: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2),
                             transform: nil)
        ripple.fillColor     = color.withAlphaComponent(0.18).cgColor
        ripple.strokeColor   = color.cgColor
        ripple.lineWidth     = 3
        ripple.contentsScale = window?.backingScaleFactor ?? 2
        ripple.position      = center
        ripple.opacity       = 0

        let scale = CABasicAnimation(keyPath: "transform.scale")
        scale.fromValue = 0.2
        scale.toValue   = 1.0
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0.9
        fade.toValue   = 0.0
        let group = CAAnimationGroup()
        group.animations = [scale, fade]
        group.duration = 0.5
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock { ripple.removeFromSuperlayer() }
        layer?.addSublayer(ripple)
        ripple.add(group, forKey: "ripple")
        CATransaction.commit()
    }

    // MARK: - Arrow

    func startArrow(at screenPoint: CGPoint) {
        endArrow()
        let style = ArrowShape.Style(color: settings.arrowNSColor, width: CGFloat(settings.arrowLineWidth),
                                     headSize: CGFloat(settings.arrowHeadSize), outline: settings.arrowOutlineEnabled)
        let arrow = ArrowShape(style: style, start: convertScreenToView(screenPoint),
                               visibleRect: bounds, contentsScale: window?.backingScaleFactor ?? 2)
        noAnimation { layer?.addSublayer(arrow.layer) }
        self.arrow = arrow
    }

    func updateArrow(time: TimeInterval) {
        guard let arrow else { return }
        noAnimation { arrow.update(tip: convertScreenToView(mousePosition), time: time) }
    }

    func endArrow() {
        guard let arrow else { return }
        self.arrow = nil
        guard arrow.isVisible else { noAnimation { arrow.layer.removeFromSuperlayer() }; return }

        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 1.0
        fade.toValue   = 0.0
        fade.duration  = 0.3
        fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock { arrow.layer.removeFromSuperlayer() }
        arrow.layer.opacity = 0
        arrow.layer.add(fade, forKey: "fade")
        CATransaction.commit()
    }

    // MARK: - Freehand

    func startFreehandDraw(at screenPoint: CGPoint, time: TimeInterval) {
        endFreehandDraw()
        let style = InkStroke.Style(color: settings.freehandNSColor, width: CGFloat(settings.freehandLineWidth),
                                    opacity: CGFloat(settings.freehandOpacity), glow: settings.freehandGlowEnabled)
        let stroke = InkStroke(style: style, start: convertScreenToView(screenPoint), time: time,
                               visibleRect: bounds, contentsScale: window?.backingScaleFactor ?? 2)
        noAnimation { layer?.addSublayer(stroke.layer) }
        strokes.append(stroke)
    }

    func addFreehandPoint(_ screenPoint: CGPoint, time: TimeInterval) {
        guard let stroke = strokes.last, !stroke.isFinished else { return }
        noAnimation { stroke.add(convertScreenToView(screenPoint), time: time) }
    }

    func endFreehandDraw() {
        guard let stroke = strokes.last, !stroke.isFinished else { return }
        stroke.finish(duration: settings.freehandFadeDuration)
    }

    /// Dissolves finished strokes; called every frame while there are any.
    func advanceStrokes(time: TimeInterval) {
        noAnimation {
            strokes.removeAll { stroke in
                guard !stroke.advance(time: time) else { return false }
                stroke.layer.removeFromSuperlayer()
                return true
            }
        }
    }

    // MARK: - Utilities

    private var screenFrame: CGRect {
        window?.convertToScreen(convert(bounds, to: nil)) ?? bounds
    }

    private func convertScreenToView(_ screenPoint: CGPoint) -> CGPoint {
        guard let window = self.window else { return screenPoint }
        return convert(window.convertPoint(fromScreen: screenPoint), from: nil)
    }

    private func noAnimation(_ block: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        block()
        CATransaction.commit()
    }
}
