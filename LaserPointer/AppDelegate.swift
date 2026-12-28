import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Initialize AppState early to register hotkeys
        _ = AppState.shared
    }
}
