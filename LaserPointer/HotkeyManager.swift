import AppKit
import KeyboardShortcuts
import QuartzCore

final class HotkeyManager {
    private weak var appState: AppState?

    private var controlHold = ModifierHold()
    private var optionHold = ModifierHold()
    /// Requires at least one empty-modifier tick after laser toggle before modifier-only
    /// shortcuts can fire, preventing spurious draws when the user releases Ctrl+Option+L.
    private var modifierArmed = false
    private var pollingTimer: Timer?
    /// Called at every modifier poll, 60 times a second while the laser is on.
    var onPoll: (() -> Void)?

    /// Whether a custom shortcut overrides the modifier-only variant. Cached because
    /// `getShortcut` decodes JSON from UserDefaults: too much for a 60 Hz poll.
    private var hasCustomArrow = false
    private var hasCustomFreehand = false
    private var defaultsObserver: NSObjectProtocol?

    func configure(appState: AppState) {
        self.appState = appState
        setupToggleLaser()
        setupArrowDraw()
        setupFreehandDraw()
        // Modifier-only polling starts/stops with the laser via startModifierPolling/stopModifierPolling
    }

    deinit {
        pollingTimer?.invalidate()
    }

    // MARK: - Toggle Laser

    private func setupToggleLaser() {
        KeyboardShortcuts.onKeyUp(for: .toggleLaser) { [weak self] in
            self?.appState?.toggleLaser()
        }
    }

    // MARK: - Arrow Draw (configured shortcut, press-and-hold)

    private func setupArrowDraw() {
        KeyboardShortcuts.onKeyDown(for: .drawArrow) { [weak self] in
            guard let appState = self?.appState else { return }
            guard appState.isLaserActive, !appState.isArrowDrawing else { return }
            appState.startArrowDraw(from: NSEvent.mouseLocation)
        }
        KeyboardShortcuts.onKeyUp(for: .drawArrow) { [weak self] in
            guard let appState = self?.appState else { return }
            guard appState.isArrowDrawing else { return }
            appState.endArrowDraw()
        }
    }

    // MARK: - Freehand Draw (configured shortcut, press-and-hold)

    private func setupFreehandDraw() {
        KeyboardShortcuts.onKeyDown(for: .drawFreehand) { [weak self] in
            guard let appState = self?.appState else { return }
            guard !appState.isFreehandDrawing else { return }
            appState.startFreehandDraw(from: [(NSEvent.mouseLocation, CACurrentMediaTime())])
        }
        KeyboardShortcuts.onKeyUp(for: .drawFreehand) { [weak self] in
            guard let appState = self?.appState else { return }
            guard appState.isFreehandDrawing else { return }
            appState.endFreehandDraw()
        }
    }

    // MARK: - Modifier-only shortcuts (Ctrl alone = arrow, Option alone = freehand)
    //
    // NSEvent.addGlobalMonitorForEvents is unreliable for flagsChanged on macOS 14+.
    // Instead we poll NSEvent.modifierFlags at 60 fps — reads hardware state directly,
    // works regardless of which app is frontmost, requires no extra permissions.
    //
    // Rules:
    //  • Modifier-only is active only when the laser is on.
    //  • If a custom shortcut is configured for an action, modifier-only is disabled
    //    for that action (and any in-progress draw is stopped immediately).
    //  • The modifier must be held briefly, without typing: see ModifierHold.

    func startModifierPolling() {
        guard pollingTimer == nil else { return }
        refreshCustomShortcuts()
        defaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.refreshCustomShortcuts() }
        let timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            self?.checkModifierFlags()
            self?.onPoll?()
        }
        RunLoop.main.add(timer, forMode: .common)
        pollingTimer = timer
    }

    private func refreshCustomShortcuts() {
        hasCustomArrow = KeyboardShortcuts.getShortcut(for: .drawArrow) != nil
        hasCustomFreehand = KeyboardShortcuts.getShortcut(for: .drawFreehand) != nil
    }

    func stopModifierPolling() {
        if let defaultsObserver { NotificationCenter.default.removeObserver(defaultsObserver) }
        defaultsObserver = nil
        pollingTimer?.invalidate()
        pollingTimer = nil
        controlHold = ModifierHold()
        optionHold = ModifierHold()
        modifierArmed = false
    }

    private func checkModifierFlags() {
        guard let appState, appState.isLaserActive else { return }

        let active = NSEvent.modifierFlags.intersection([.option, .control, .command, .shift])

        if !modifierArmed {
            if active == [] { modifierArmed = true }
            return
        }

        let now = CACurrentMediaTime()
        let position = NSEvent.mouseLocation
        // Only queried while a modifier is down. Tells how long ago, never which key.
        let lastKeyDown = active == [] ? 0 : now
            - CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown)

        // --- Ctrl alone → Arrow ---
        switch controlHold.update(isHeld: active == .control && !hasCustomArrow,
                                  lastKeyDown: lastKeyDown, position: position, time: now) {
        case .start(let samples): if !appState.isArrowDrawing { appState.startArrowDraw(from: samples[0].position) }
        case .end: if appState.isArrowDrawing { appState.endArrowDraw() }
        case nil: break
        }

        // --- Option alone → Freehand ---
        switch optionHold.update(isHeld: active == .option && !hasCustomFreehand,
                                 lastKeyDown: lastKeyDown, position: position, time: now) {
        case .start(let samples): if !appState.isFreehandDrawing { appState.startFreehandDraw(from: samples) }
        case .end: if appState.isFreehandDrawing { appState.endFreehandDraw() }
        case nil: break
        }
    }
}
