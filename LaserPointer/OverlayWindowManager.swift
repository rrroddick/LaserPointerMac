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
    private var arrowStartPoint: CGPoint?
    private var isFreehandDrawing = false
    private var trail = CometTrail()
    private let settings = SettingsStore.shared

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
        if isLaserActive, settings.laserTrailEnabled, !isArrowDrawing, !isFreehandDrawing {
            trailPoints = trail.advance(to: position, time: time, duration: settings.laserTrailDuration)
        } else if !trail.isEmpty {
            trail.clear()
        }
        for window in windows {
            let view = window.overlayView
            view.mousePosition = position
            if isFreehandDrawing { view.addFreehandPoint(position) }
            view.updateTrail(trailPoints)
        }
    }

    func setArrowDrawing(_ drawing: Bool) {
        isArrowDrawing = drawing
        for window in windows { window.overlayView.isArrowDrawing = drawing }
    }

    func setArrowStartPoint(_ point: CGPoint?) {
        arrowStartPoint = point
        for window in windows { window.overlayView.arrowStartPoint = point }
    }

    func startFreehandDraw(at position: CGPoint) {
        isFreehandDrawing = true
        createWindowsIfNeeded()
        for window in windows { window.overlayView.startFreehandDraw(at: position) }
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
            window.overlayView.onStrokesFinished = { [weak self] in self?.removeWindowsIfIdle() }
            return window
        }
    }

    /// With the laser off, windows stay only until the last freehand stroke has faded.
    private func removeWindowsIfIdle() {
        guard !isLaserActive, !isFreehandDrawing,
              !windows.contains(where: { $0.overlayView.hasStrokes }) else { return }
        removeWindows()
    }

    private func removeWindows() {
        for window in windows { window.orderOut(nil) }
        windows.removeAll()
    }

    @objc private func screensChanged() {
        guard !windows.isEmpty, layout != .current else { return }
        removeWindows()
        guard isLaserActive || isFreehandDrawing else { return }
        createWindowsIfNeeded()
        setArrowDrawing(isArrowDrawing)
        setArrowStartPoint(arrowStartPoint)
        if isFreehandDrawing {
            for window in windows { window.overlayView.startFreehandDraw(at: mousePosition) }
        }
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

    var isArrowDrawing: Bool = false {
        didSet {
            guard isArrowDrawing != oldValue else { return }
            if !isArrowDrawing {
                noAnimation { arrowLayer.path = nil; arrowLayer.isHidden = true }
            }
        }
    }

    var arrowStartPoint: CGPoint? = nil {
        didSet { if arrowStartPoint != oldValue { updateArrowPath() } }
    }

    /// Called when the last fading stroke has disappeared.
    var onStrokesFinished: (() -> Void)?
    var hasStrokes: Bool { !strokeLayers.isEmpty }

    // Every stroke owns its layer, so a new one can start while older ones still fade.
    private var strokeLayers: [CAShapeLayer] = []
    private var currentStroke: (layer: CAShapeLayer, path: CGMutablePath, last: CGPoint)?

    private let settings = SettingsStore.shared
    private var cancellables = Set<AnyCancellable>()

    // Dot / Ring rendered by CAShapeLayer.
    private let laserShapeLayer = CAShapeLayer()
    // Glow rendered as a pre-baked CGImage inside a plain CALayer.
    // Using CALayer (not CAGradientLayer) so that transform and opacity
    // animations work reliably on macOS — CAGradientLayer ignores them.
    private let laserGlowLayer  = CALayer()

    private let trailLayers = (0..<CometTrail.layerCount).map { _ in CAShapeLayer() }
    private let arrowLayer  = CAShapeLayer()
    private var isTrailVisible = false
    private var pulsingLayer: CALayer?

    private static let minFreehandDistanceSq: CGFloat = 4

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        setupLayers()
        observeSettings()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    // MARK: - Layout

    override func layout() {
        super.layout()
        noAnimation {
            arrowLayer.bounds = bounds
        }
    }

    // MARK: - Layer Setup

    private func setupLayers() {
        guard let root = layer else { return }
        root.isOpaque = false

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
        laserGlowLayer.minificationFilter = .trilinear   // 512 px image, often shown much smaller
        root.addSublayer(laserGlowLayer)

        arrowLayer.isHidden    = true
        arrowLayer.anchorPoint = .zero
        arrowLayer.position    = .zero
        arrowLayer.bounds      = bounds
        arrowLayer.lineCap     = .round
        arrowLayer.lineJoin    = .round
        root.addSublayer(arrowLayer)

        updateLaserStyle()
    }

    /// Layers we add ourselves don't inherit the screen's scale: without this, shapes
    /// are rasterized at 1x and look soft on Retina.
    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        updateContentsScale()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateContentsScale()
        if window != nil { updateLaserStyle() }   // HDR support depends on the screen
    }

    private func updateContentsScale() {
        guard let scale = window?.backingScaleFactor else { return }
        noAnimation {
            for shape in trailLayers + strokeLayers + [laserShapeLayer, arrowLayer] {
                shape.contentsScale = scale
            }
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
        }

        updateTrailStyle(color: color)
        updateLaserVisibility()
        updateArrowStyle()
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

    private func updateLaserVisibility() {
        let isGlow = settings.laserType == .glow
        let laserLayer: CALayer = isGlow ? laserGlowLayer : laserShapeLayer
        let otherLayer: CALayer = isGlow ? laserShapeLayer : laserGlowLayer
        let position = convertScreenToView(mousePosition)
        // Screens the laser doesn't touch have nothing to redraw. (0.55: the pulse scales to 1.1)
        let reach = laserLayer.bounds.width * 0.55
        let visible = isLaserActive
            && bounds.insetBy(dx: -reach, dy: -reach).contains(position)
        if visible || !laserLayer.isHidden || !otherLayer.isHidden {
            noAnimation {
                laserLayer.position = position
                laserLayer.isHidden = !visible
                otherLayer.isHidden = true
            }
        }
        updatePulseAnimation()
    }

    private func updatePulseAnimation() {
        let target: CALayer? = isLaserActive && settings.laserAnimationEnabled
            ? (settings.laserType == .glow ? laserGlowLayer : laserShapeLayer) : nil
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

    private func updateArrowStyle() {
        let color = settings.arrowNSColor
        noAnimation {
            arrowLayer.strokeColor = color.cgColor
            arrowLayer.fillColor   = color.cgColor
            arrowLayer.lineWidth   = CGFloat(settings.arrowLineWidth)
        }
    }

    // MARK: - Position Updates

    private func updatePositions() {
        guard window != nil else { return }
        updateLaserVisibility()
        if isArrowDrawing { updateArrowPath() }
    }

    /// Ribbon points in screen coordinates; empty hides the trail.
    func updateTrail(_ points: [CometTrail.Point]) {
        let width = max(CGFloat(settings.laserSize) * 0.38, 4)
        var visible = false
        if let window, let first = points.first {
            var minP = first.position, maxP = first.position
            for p in points {
                minP.x = min(minP.x, p.position.x); minP.y = min(minP.y, p.position.y)
                maxP.x = max(maxP.x, p.position.x); maxP.y = max(maxP.y, p.position.y)
            }
            visible = CGRect(x: minP.x, y: minP.y, width: maxP.x - minP.x, height: maxP.y - minP.y)
                .insetBy(dx: -width, dy: -width).intersects(window.frame)
        }
        guard visible || isTrailVisible else { return }
        isTrailVisible = visible
        let origin = window?.frame.origin ?? .zero
        noAnimation {
            for (i, trailLayer) in trailLayers.enumerated() {
                trailLayer.isHidden = !visible
                trailLayer.path = visible
                    ? CometTrail.path(points, layer: i, width: width, origin: origin) : nil
            }
        }
    }

    private func updateArrowPath() {
        guard isArrowDrawing, let start = arrowStartPoint, window != nil else { return }
        let startView = convertScreenToView(start)
        let endView   = convertScreenToView(mousePosition)

        let dx = endView.x - startView.x
        let dy = endView.y - startView.y
        let length = sqrt(dx * dx + dy * dy)
        guard length > 5 else { return }

        let angle     = atan2(dy, dx)
        let headSize  = CGFloat(settings.arrowHeadSize)
        let headAngle: CGFloat = .pi / 6

        let p1 = CGPoint(x: endView.x - headSize * cos(angle - headAngle),
                         y: endView.y - headSize * sin(angle - headAngle))
        let p2 = CGPoint(x: endView.x - headSize * cos(angle + headAngle),
                         y: endView.y - headSize * sin(angle + headAngle))

        let path = CGMutablePath()
        path.move(to: startView)
        path.addLine(to: endView)
        path.move(to: endView)
        path.addLine(to: p1)
        path.addLine(to: p2)
        path.closeSubpath()

        noAnimation { arrowLayer.path = path; arrowLayer.isHidden = false }
    }

    // MARK: - Freehand

    func startFreehandDraw(at screenPoint: CGPoint) {
        if currentStroke != nil { endFreehandDraw() }
        let start = convertScreenToView(screenPoint)
        let path = CGMutablePath()
        path.move(to: start)

        let stroke = CAShapeLayer()
        stroke.fillColor     = nil
        stroke.strokeColor   = settings.freehandNSColor.withAlphaComponent(CGFloat(settings.freehandOpacity)).cgColor
        stroke.lineWidth     = CGFloat(settings.freehandLineWidth)
        stroke.lineCap       = .round
        stroke.lineJoin      = .round
        stroke.contentsScale = window?.backingScaleFactor ?? 2
        noAnimation { layer?.addSublayer(stroke) }
        strokeLayers.append(stroke)
        currentStroke = (stroke, path, start)
    }

    func addFreehandPoint(_ screenPoint: CGPoint) {
        guard let stroke = currentStroke else { return }
        let point = convertScreenToView(screenPoint)
        let dx = point.x - stroke.last.x
        let dy = point.y - stroke.last.y
        guard dx * dx + dy * dy >= Self.minFreehandDistanceSq else { return }

        stroke.path.addLine(to: point)
        currentStroke?.last = point

        // Off-screen segments only extend the path; the layer is touched when they show.
        let margin = stroke.layer.lineWidth
        let segment = CGRect(x: min(point.x, stroke.last.x), y: min(point.y, stroke.last.y),
                             width: abs(dx), height: abs(dy)).insetBy(dx: -margin, dy: -margin)
        if segment.intersects(bounds) { noAnimation { stroke.layer.path = stroke.path } }
    }

    func endFreehandDraw() {
        guard let stroke = currentStroke?.layer else { return }
        currentStroke = nil
        guard stroke.path != nil else { removeStroke(stroke); return }

        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 1.0
        fade.toValue   = 0.0
        fade.duration  = settings.freehandFadeDuration
        fade.fillMode  = .forwards
        fade.isRemovedOnCompletion = false

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            self?.removeStroke(stroke)
            self?.onStrokesFinished?()
        }
        stroke.add(fade, forKey: "fade")
        CATransaction.commit()
    }

    private func removeStroke(_ stroke: CAShapeLayer) {
        noAnimation { stroke.removeFromSuperlayer() }
        strokeLayers.removeAll { $0 === stroke }
    }

    // MARK: - Utilities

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
