import Foundation
import Observation

/// The one timer that every screen shows: a `SavedState`, and what has to happen when it changes.
///
/// Two rules are kept here, and not left to the controls. A run that is counting cannot be thrown
/// away: a reset is refused until it is paused or has run out, and a new mode or length until it
/// has been reset. And a reset can be taken back until something else is started or set.
///
/// What it touches comes in through `Dependencies`, so it runs on Linux with a dictionary for a
/// store and a variable for a clock. The app's own is `TimerModel.shared`.
@MainActor @Observable
final class TimerModel {
    typealias Mode = TimerState.Mode
    typealias Phase = TimerState.Phase
    typealias Reading = TimerState.Reading

    @MainActor
    struct Dependencies {
        var store: any KeyValueStore
        var now: @MainActor () -> Date = { Date() }
        var capture: @MainActor (_ event: String, _ properties: [String: Any]) -> Void = { _, _ in }
        /// Told whether the app has to stay alive in the background, again whenever that is worth
        /// repeating.
        var keepalive: @MainActor (_ wanted: Bool) -> Void = { _ in }
    }

    static let stateKey = "state"
    static let keepRunningKey = "keepRunningWhenLocked"

    private let deps: Dependencies

    /// Everything that is saved. Written by `update` and nowhere else.
    private var state: SavedState

    /// The run that the last reset threw away.
    private var discarded: TimerState?

    /// The phase the run is in. It follows from the time like everything else, but a control has
    /// to hear of it when nothing is touched, so it is kept, and moved on by `wake`.
    private(set) var phase = Phase.normal

    /// The screens that show the clock, by the identifier of their scene's session.
    private(set) var displays: [String: DisplayKind] = [:]

    /// When this last caught up with a clock that had gone on without it. The screens count their
    /// ticks from here, so that catching up starts their tickers over.
    private(set) var tickingSince: Date

    private var keepRunning: Bool
    @ObservationIgnored private var wake: Task<Void, Never>?

    init(_ deps: Dependencies) {
        self.deps = deps
        let now = deps.now()
        let saved = deps.store.data(forKey: Self.stateKey)
            .flatMap { try? JSONDecoder().decode(SavedState.self, from: $0) }
        state = saved?.restored(at: now) ?? SavedState(savedAt: now)
        keepRunning = deps.store.bool(forKey: Self.keepRunningKey)
        tickingSince = now
        refresh(at: now)
    }

    // MARK: The clock

    /// The time on the clock the timer runs on.
    var now: Date { deps.now() }

    /// The timer at this moment, which is the only moment a screen can ask for. The date that a
    /// `TimelineView` hands its content is not it: on a device that slept, that one can be stale.
    var reading: Reading { state.timer.reading(at: deps.now()) }

    var elapsed: TimeInterval { state.timer.elapsed(at: deps.now()) }

    /// How often a screen has something new to draw: all the time while the clock moves, once a
    /// second for the time of day, and otherwise when something changes, which it hears about.
    var tickInterval: TimeInterval {
        if isRunning { return 0.05 }
        return showClock && !blackout ? 1 : 60
    }

    // MARK: The run

    /// There is no run; the timer can be set up.
    var isPristine: Bool { state.timer.isPristine }

    /// A countdown reached zero and stopped there.
    var isFinished: Bool { phase == .overtime && !countOvertime && !isPristine }

    /// Counting, as anyone looking at it would say.
    var isRunning: Bool { state.timer.isActive && !isFinished }

    var canReset: Bool { !isPristine && (!state.timer.isActive || phase == .overtime) }

    var canUndoReset: Bool { discarded != nil }

    /// Starts, goes on, or starts over from 0:00.
    func start() {
        let now = deps.now()
        var began = false
        update(at: now) { began = $0.timer.start(at: now) }
        discarded = nil
        guard began else { return }
        capture("timer_started", ["mode": mode.rawValue, "duration_seconds": Int(target)])
    }

    func pause() {
        let now = deps.now()
        update(at: now) { $0.timer.pause(at: now) }
    }

    func toggle() {
        // Asked of the clock and not of `phase`, which is only as fresh as the last wake.
        let now = deps.now()
        if state.timer.isActive && !state.timer.isFinished(at: now) { pause() } else { start() }
    }

    /// Throws the run away, unless it is still counting. True if it did.
    @discardableResult
    func reset() -> Bool {
        let now = deps.now()
        guard state.timer.canReset(at: now) else { return false }
        let run = state.timer
        update(at: now) { $0.timer.reset() }
        discarded = run
        capture("timer_reset", [:])
        return true
    }

    /// Puts back the run that the last reset threw away. One that was counting has gone on
    /// counting, because a run is a date.
    func undoReset() {
        guard let run = discarded else { return }
        update {
            // What was set in the meantime stays set.
            var run = run
            run.warnAt = $0.timer.warnAt
            run.countOvertime = $0.timer.countOvertime
            $0.timer = run
        }
        discarded = nil
        capture("reset_undone", [:])
    }

    /// More or less time on the clock: time left on a countdown, time gone on a stopwatch.
    func nudge(by seconds: TimeInterval) {
        let now = deps.now()
        update(at: now) { $0.timer.nudge(by: seconds, at: now) }
    }

    /// Makes the clock read `seconds` now, running or not.
    func setReading(_ seconds: TimeInterval) {
        let now = deps.now()
        if !isPristine { capture("time_set", ["mode": mode.rawValue]) }
        discarded = nil
        update(at: now) { $0.timer.setReading(seconds, at: now) }
    }

    // MARK: What it is set to

    /// Can only be changed while there is no run.
    var mode: Mode {
        get { state.timer.mode }
        set {
            guard isPristine, newValue != mode else { return }
            discarded = nil
            update { $0.timer.setMode(newValue) }
        }
    }

    /// The length of a countdown. Can only be changed while there is no run; one that is under
    /// way is given a new time with `setReading`.
    var duration: TimeInterval {
        get { state.timer.duration }
        set {
            guard isPristine, newValue != duration else { return }
            discarded = nil
            update { $0.timer.setDuration(newValue) }
        }
    }

    var extraTime: TimeInterval { state.timer.extraTime }

    /// What this run counts down from: the length, and what was added to it since.
    var target: TimeInterval { state.timer.target }

    /// When the clock is asked to turn amber, in seconds left; 0 for never.
    var warnAt: TimeInterval {
        get { state.timer.warnAt }
        set { update { $0.timer.warnAt = newValue } }
    }

    /// When it will, which for a short countdown is later.
    var amberAt: TimeInterval { state.timer.amberAt }

    var countOvertime: Bool {
        get { state.timer.countOvertime }
        set { update { $0.timer.countOvertime = newValue } }
    }

    /// Whether a connected display goes on when the device is locked. It is about the room's
    /// hardware and not about one event, so it is saved by itself and never goes stale.
    var keepRunningWhenLocked: Bool {
        get { keepRunning }
        set {
            guard newValue != keepRunning else { return }
            keepRunning = newValue
            deps.store.set(newValue, forKey: Self.keepRunningKey)
            updateKeepalive()
        }
    }

    // MARK: What else is on the screen

    /// The line for the speaker. Writing one does not show it; clearing it takes it off.
    var message: String {
        get { state.message }
        set {
            let text = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            update {
                $0.message = text
                if text.isEmpty { $0.showMessage = false }
            }
        }
    }

    /// Never true without a message.
    var showMessage: Bool {
        get { state.showMessage }
        set {
            guard newValue != showMessage, !(newValue && message.isEmpty) else { return }
            update { $0.showMessage = newValue }
            if newValue { capture("message_shown", [:]) }
        }
    }

    /// The time of day.
    var showClock: Bool {
        get { state.showClock }
        set { update { $0.showClock = newValue } }
    }

    /// Only with a screen connected: without one there is no room to hide the clock from.
    var canBlackOut: Bool { !displays.isEmpty }

    /// Never true without a screen. One that comes loose while the room is dark is still dark when
    /// it is back.
    var blackout: Bool {
        get { state.blackout && canBlackOut }
        set {
            guard canBlackOut else { return }
            update { $0.blackout = newValue }
        }
    }

    // MARK: Screens

    /// The operator's own device became the screen. It is not one of `displays`, which are what
    /// the clock is shown on besides it.
    func filledTheDevice() {
        capture("full_screen_entered", [:])
    }

    func displayConnected(id: String, kind: DisplayKind) {
        displays[id] = kind
        deps.capture("display_connected", ["display": kind.rawValue])
        updateKeepalive()
    }

    func displayDisconnected(id: String) {
        guard displays.removeValue(forKey: id) != nil else { return }
        deps.capture("display_disconnected", [:])
        updateKeepalive()
    }

    /// Forgets display windows whose session is gone. A window closed while the app was in the
    /// background is not always reported. Only windows are judged: a whole display's scene is the
    /// system's, and goes when the cable does.
    func pruneDisplays(keeping openSessions: Set<String>) {
        for (id, kind) in displays where kind == .window && !openSessions.contains(id) {
            displayDisconnected(id: id)
        }
    }

    // MARK: Keeping up

    /// Catches up after a time in which nothing here ran: the app was suspended, or the device
    /// slept. The keepalive is told again because its audio can have been interrupted and the end
    /// of that never reported.
    func resync() {
        let now = deps.now()
        tickingSince = now
        refresh(at: now)
        updateKeepalive()
    }

    private func updateKeepalive() {
        deps.keepalive(keepRunning && !displays.isEmpty)
    }

    /// The only way `state` changes, so that no change goes unsaved or leaves `phase` behind. One
    /// that changes nothing is dropped.
    private func update(at now: Date? = nil, _ change: (inout SavedState) -> Void) {
        let now = now ?? deps.now()
        var next = state
        change(&next)
        guard next != state else { return }
        next.savedAt = now
        state = next
        save()
        refresh(at: now)
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(state) else { return }
        deps.store.set(data, forKey: Self.stateKey)
    }

    /// Settles what follows from the time, and asks to be called again at the next moment that
    /// would change the answer.
    private func refresh(at now: Date) {
        let current = state.timer.phase(at: now)
        if current != phase { phase = current }
        if !state.timer.usedMarkReported, state.timer.isUsed(at: now) {
            // Nobody touched anything, so `savedAt` stays as it is.
            state.timer.markUsedReported()
            save()
            capture("timer_used", ["duration_seconds": Int(target)])
        }
        wake?.cancel()
        wake = nil
        guard let delay = state.timer.secondsToNextEvent(at: now) else { return }
        wake = Task { [weak self] in
            // A sleep is not measured on the clock the timer runs on. Where the two disagree the
            // moment has not come yet on waking, and this goes round again; the floor keeps it
            // from spinning.
            try? await Task.sleep(for: .seconds(max(delay, 0.01)))
            guard let self, !Task.isCancelled else { return }
            self.refresh(at: self.deps.now())
        }
    }

    /// An event, with who could see the clock when it happened.
    private func capture(_ event: String, _ properties: [String: Any]) {
        deps.capture(event, properties.merging(["display": DisplayKind.audience(of: displays)]) { own, _ in own })
    }
}
