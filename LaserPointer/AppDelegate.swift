import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private static let welcomeShownKey = "welcomeShown"
    private var welcomeWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Initialize AppState early to register hotkeys
        _ = AppState.shared

        if !UserDefaults.standard.bool(forKey: Self.welcomeShownKey) {
            UserDefaults.standard.set(true, forKey: Self.welcomeShownKey)
            showWelcome()
        }
    }

    private func showWelcome() {
        let view = WelcomeView { [weak self] in self?.welcomeWindow?.close() }
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.title = "LaserPointer"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.delegate = self
        welcomeWindow = window
        NSApp.activate(ignoringOtherApps: true)
        center(window)
        window.makeKeyAndOrderFront(nil)
        // SwiftUI settles the final height in the first layout pass, growing downwards.
        DispatchQueue.main.async { [weak self] in self?.center(window) }
    }

    /// Exact center: `NSWindow.center()` deliberately places windows higher.
    private func center(_ window: NSWindow) {
        window.layoutIfNeeded()
        guard let area = (window.screen ?? NSScreen.main)?.visibleFrame else { return }
        window.setFrameOrigin(NSPoint(x: (area.midX - window.frame.width / 2).rounded(),
                                      y: (area.midY - window.frame.height / 2).rounded()))
    }

    func windowWillClose(_ notification: Notification) { welcomeWindow = nil }
}
