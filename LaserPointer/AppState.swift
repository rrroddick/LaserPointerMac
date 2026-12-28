import AppKit
import Combine

final class AppState: ObservableObject {
    static let shared = AppState()

    @Published private(set) var isLaserActive = false
    private(set) var isArrowDrawing = false
    private(set) var isFreehandDrawing = false
    var arrowStartPoint: CGPoint? = nil
    var currentMousePosition: CGPoint = .zero

    let settings = SettingsStore.shared
    let overlayManager = OverlayWindowManager()
    private let mouseTracker = MouseTracker()
    private let hotkeyManager = HotkeyManager()

    private init() {
        mouseTracker.onFrame = { [weak self] position, time in
            self?.currentMousePosition = position
            self?.overlayManager.updateFrame(position: position, time: time)
        }
        hotkeyManager.configure(appState: self)
    }

    func toggleLaser() {
        isLaserActive.toggle()
        if isLaserActive {
            currentMousePosition = NSEvent.mouseLocation
            overlayManager.setLaserActive(true, position: currentMousePosition)
            hotkeyManager.startModifierPolling()
        } else {
            endArrowDraw()
            endFreehandDraw()
            overlayManager.setLaserActive(false, position: currentMousePosition)
            hotkeyManager.stopModifierPolling()
        }
        updateTracking()
    }

    /// Freehand also works with the laser off, so tracking follows either of them.
    private func updateTracking() {
        if isLaserActive || isFreehandDrawing {
            mouseTracker.startTracking()
        } else {
            mouseTracker.stopTracking()
        }
    }

    func startArrowDraw() {
        arrowStartPoint = currentMousePosition
        isArrowDrawing = true
        overlayManager.setArrowDrawing(true)
        overlayManager.setArrowStartPoint(currentMousePosition)
    }

    func endArrowDraw() {
        isArrowDrawing = false
        arrowStartPoint = nil
        overlayManager.setArrowDrawing(false)
        overlayManager.setArrowStartPoint(nil)
    }

    func startFreehandDraw() {
        isFreehandDrawing = true
        currentMousePosition = NSEvent.mouseLocation
        overlayManager.startFreehandDraw(at: currentMousePosition)
        updateTracking()
    }

    func endFreehandDraw() {
        guard isFreehandDrawing else { return }
        isFreehandDrawing = false
        overlayManager.endFreehandDraw()
        updateTracking()
    }
}
