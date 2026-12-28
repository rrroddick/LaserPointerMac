import AppKit
import QuartzCore

/// Samples the global cursor position once per display refresh.
///
/// Reads `NSEvent.mouseLocation` (public API, no permission needed) from a display link
/// of the screen the cursor is on, so updates are in phase with that screen at its own
/// refresh rate (60 Hz external, 120 Hz ProMotion…).
final class MouseTracker: NSObject {
    /// Called on the main thread every frame, until the cursor has been still for
    /// `restDelay` (longer than the longest comet trail).
    var onFrame: ((_ position: CGPoint, _ time: TimeInterval) -> Void)?

    /// Called on the main thread when a mouse button was pressed since the last frame.
    var onClick: ((_ position: CGPoint) -> Void)?

    /// While true, frames keep coming even with a still cursor.
    var needsFrames: (() -> Bool)?

    private static let restDelay: TimeInterval = 1.2
    private static let clickInterval: TimeInterval = 1.0 / 70   // reading the counters isn't free
    private var lastPosition: CGPoint = .zero
    private var lastActivity: TimeInterval = 0
    private var lastClickCheck: TimeInterval = 0
    private var clickCount: UInt32 = 0
    private var link: CADisplayLink?
    private var linkFrame: CGRect = .null
    private var layout: ScreenLayout?

    func startTracking() {
        guard link == nil else { return }
        clickCount = Self.currentClickCount
        lastActivity = CACurrentMediaTime()
        attach(to: NSEvent.mouseLocation)
        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    func stopTracking() {
        link?.invalidate()   // also breaks the link → self retain
        link = nil
        NotificationCenter.default.removeObserver(self)
    }

    private func attach(to position: CGPoint) {
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(position, $0.frame, false) })
                ?? NSScreen.main ?? NSScreen.screens.first else { return }
        link?.invalidate()
        let newLink = screen.displayLink(target: self, selector: #selector(tick))
        let maxRate = Float(max(screen.maximumFramesPerSecond, 60))
        newLink.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: maxRate, preferred: maxRate)
        newLink.add(to: .main, forMode: .common)
        link = newLink
        linkFrame = screen.frame
        layout = .current
    }

    @objc private func tick(_ sender: CADisplayLink) { update() }

    private func update() {
        let position = NSEvent.mouseLocation
        let time = CACurrentMediaTime()
        if !NSMouseInRect(position, linkFrame, false),
           NSScreen.screens.contains(where: { NSMouseInRect(position, $0.frame, false) }) {
            attach(to: position)
        }
        if position != lastPosition {
            lastPosition = position
            lastActivity = time
        }
        onFrame?(position, time)

        if time - lastClickCheck >= Self.clickInterval {
            lastClickCheck = time
            let clicks = Self.currentClickCount
            if clicks != clickCount {
                clickCount = clicks
                lastActivity = time
                onClick?(position)
            }
        }
        if time - lastActivity > Self.restDelay, needsFrames?() != true { link?.isPaused = true }
    }

    /// Restarts frames after a rest.
    func wake() {
        guard let link, link.isPaused else { return }
        lastActivity = CACurrentMediaTime()
        link.isPaused = false
        update()
    }

    /// Cheap check for callers that poll anyway: wakes up on movement or click.
    func wakeIfNeeded() {
        guard link?.isPaused == true,
              NSEvent.mouseLocation != lastPosition || Self.currentClickCount != clickCount else { return }
        wake()
    }

    /// System-wide counter: unlike sampling the button state it can't miss a quick tap,
    /// and unlike an event tap it needs no permission.
    private static var currentClickCount: UInt32 {
        CGEventSource.counterForEventType(.combinedSessionState, eventType: .leftMouseDown)
            &+ CGEventSource.counterForEventType(.combinedSessionState, eventType: .rightMouseDown)
    }

    @objc private func screensChanged() {
        if link != nil, layout != .current { attach(to: NSEvent.mouseLocation) }
    }
}
