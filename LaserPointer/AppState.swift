import AppKit
import Combine

final class AppState: ObservableObject {
    static let shared = AppState()

    @Published private(set) var isLaserActive = false
    private(set) var isArrowDrawing = false
    private(set) var isFreehandDrawing = false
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
        mouseTracker.onClick = { [weak self] in self?.overlayManager.showClick(at: $0) }
        mouseTracker.needsFrames = { [weak self] in self?.overlayManager.needsFrames ?? false }
        hotkeyManager.onPoll = { [weak self] in self?.mouseTracker.wakeIfNeeded() }
        overlayManager.onStrokesFinished = { [weak self] in self?.updateTracking() }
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

    /// Freehand also works with the laser off, and its strokes need frames to dissolve.
    private func updateTracking() {
        if isLaserActive || isFreehandDrawing || overlayManager.hasStrokes {
            mouseTracker.startTracking()
        } else {
            mouseTracker.stopTracking()
        }
    }

    func startArrowDraw(from start: CGPoint) {
        isArrowDrawing = true
        overlayManager.startArrowDraw(from: start)
        mouseTracker.wake()
    }

    func endArrowDraw() {
        guard isArrowDrawing else { return }
        isArrowDrawing = false
        overlayManager.endArrowDraw()
    }

    /// `samples`: the first point, plus any movement made before the gesture was recognized.
    func startFreehandDraw(from samples: [ModifierHold.Sample]) {
        isFreehandDrawing = true
        overlayManager.startFreehandDraw(from: samples)
        updateTracking()
        mouseTracker.wake()
    }

    func endFreehandDraw() {
        guard isFreehandDrawing else { return }
        isFreehandDrawing = false
        overlayManager.endFreehandDraw()
        updateTracking()
    }
}
