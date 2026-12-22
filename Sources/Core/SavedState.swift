import Foundation

/// Everything a relaunch gets back, stored as one JSON value on every change. iOS kills an app in
/// the background whenever it wants the memory, and the operator looking something up is enough.
///
/// **This is a file format.** Versions from 1.2 (9) on have written it. It decodes whole or not at
/// all, so a property added here or in `TimerState` has to be optional: without that, the update
/// that brings it silently discards everyone's settings. `SavedStateTests` holds a stored value.
struct SavedState: Codable, Equatable, Sendable {
    /// When anything in here last changed.
    var savedAt: Date
    var timer = TimerState()
    var message = ""
    var showMessage = false
    var showClock = false
    var blackout = false

    /// How long after its last change a session is still taken for the same event.
    static let sessionLifetime: TimeInterval = 12 * 60 * 60

    /// What a launch at `now` comes back to. Within `sessionLifetime`, everything. After it, the
    /// settings: a clock left running is reset, so that yesterday's countdown does not greet the
    /// morning fourteen hours over, and nothing is left on or over the screen. A paused time is
    /// kept however old it is, because somebody may have come back for it.
    ///
    /// A save from the future means the device's clock was moved, and is treated as an old one.
    func restored(at now: Date) -> SavedState {
        let age = now.timeIntervalSince(savedAt)
        guard age < -60 || age > Self.sessionLifetime else { return self }
        var stale = self
        if stale.timer.isActive { stale.timer.reset() }
        stale.showMessage = false
        stale.blackout = false
        return stale
    }
}

/// As much of `UserDefaults` as the timer needs, so that a test can pass a dictionary.
protocol KeyValueStore: AnyObject {
    func data(forKey defaultName: String) -> Data?
    func bool(forKey defaultName: String) -> Bool
    func set(_ value: Any?, forKey defaultName: String)
}

extension UserDefaults: KeyValueStore {}
