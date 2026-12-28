import AppKit
import QuartzCore

/// Samples the global cursor position once per display refresh.
///
/// Reads `NSEvent.mouseLocation` (public API, no permission needed) from a display link
/// of the screen the cursor is on, so updates are in phase with that screen at its own
/// refresh rate (60 Hz external, 120 Hz ProMotion…).
final class MouseTracker: NSObject {
    /// Called on the main thread every frame, even when the cursor is still
    /// (the comet trail has to decay).
    var onFrame: ((_ position: CGPoint, _ time: TimeInterval) -> Void)?

    /// Called on the main thread when a mouse button was pressed since the last frame.
    var onClick: ((_ position: CGPoint) -> Void)?

    private var clickCount: UInt32 = 0
    private var link: CADisplayLink?
    private var linkFrame: CGRect = .null
    private var layout: ScreenLayout?

    func startTracking() {
        guard link == nil else { return }
        clickCount = Self.currentClickCount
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

    @objc private func tick(_ sender: CADisplayLink) {
        let position = NSEvent.mouseLocation
        if !NSMouseInRect(position, linkFrame, false),
           NSScreen.screens.contains(where: { NSMouseInRect(position, $0.frame, false) }) {
            attach(to: position)
        }
        onFrame?(position, CACurrentMediaTime())
        let clicks = Self.currentClickCount
        if clicks != clickCount {
            clickCount = clicks
            onClick?(position)
        }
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
