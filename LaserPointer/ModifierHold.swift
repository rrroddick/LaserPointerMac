import Foundation

/// Decides when a modifier held on its own means "draw".
///
/// Drawing starts after a short hold, so ⌃C or an accented letter never triggers it, and
/// typing any key cancels until the modifier is released. The movement made while waiting
/// is handed over on start: nothing of the gesture is lost.
struct ModifierHold {
    typealias Sample = (position: CGPoint, time: TimeInterval)
    enum Action {
        case start([Sample])
        case end
    }

    static let delay: TimeInterval = 0.15

    private enum State {
        case released
        case waiting([Sample])
        case drawing(since: TimeInterval)
        case cancelled
    }
    private var state = State.released

    /// - Parameter lastKeyDown: time of the last non-modifier key press.
    mutating func update(isHeld: Bool, lastKeyDown: TimeInterval,
                         position: CGPoint, time: TimeInterval) -> Action? {
        guard isHeld else {
            defer { state = .released }
            if case .drawing = state { return .end }
            return nil
        }
        switch state {
        case .released:
            state = .waiting([(position, time)])
        case .waiting(var samples):
            let pressed = samples[0].time
            if lastKeyDown > pressed { state = .cancelled; return nil }
            samples.append((position, time))
            if time - pressed >= Self.delay {
                state = .drawing(since: pressed)
                return .start(samples)
            }
            state = .waiting(samples)
        case .drawing(let since):
            if lastKeyDown > since { state = .cancelled; return .end }
        case .cancelled:
            break
        }
        return nil
    }
}
