import Foundation

/// The timer as a value: what it is set to, and the run. Every question about time and every
/// change takes `now`, so nothing here needs a clock, a screen or an actor.
///
/// Nothing ticks. A run is the date it started and what was counted before that, so every screen
/// agrees, and a run goes on through the app being suspended, killed or asleep. The dates are
/// wall-clock ones because no other clock survives a relaunch.
///
/// The names and raw values of the stored properties are the save format (`SavedState`).
struct TimerState: Codable, Equatable, Sendable {
    enum Mode: String, Codable, CaseIterable, Identifiable, Sendable {
        case countdown, stopwatch

        var id: Self { self }
        var title: String { self == .countdown ? "Countdown" : "Stopwatch" }
    }

    /// What the colour of the clock says.
    enum Phase: Equatable, Sendable { case normal, warning, overtime }

    /// The timer at one moment, ready to be drawn.
    struct Reading: Equatable, Sendable {
        /// `12:35`, `1:02:05`, or `+0:11` past zero.
        var text: String
        var phase: Phase
        /// Seconds until zero, negative past it and 0 for a countdown that stops there. Nil for
        /// a stopwatch, which is not on its way anywhere.
        var remaining: TimeInterval?
        /// How much of a countdown is left, 1 to 0. Nil for a stopwatch.
        var fractionLeft: Double?
    }

    // MARK: What it is set to

    private(set) var mode: Mode = .countdown
    /// The length a countdown starts from, and returns to on a reset.
    private(set) var duration: TimeInterval = 5 * 60
    /// Seconds left when the clock is to turn amber; 0 for never. `amberAt` is when it does.
    var warnAt: TimeInterval = 60
    /// Whether a countdown goes on past zero. It decides what is shown and never what is counted,
    /// so it can be changed at any moment and loses nothing.
    var countOvertime = true

    // MARK: The run

    /// What this run was given on top of `duration`, or, negative, what it lost.
    private(set) var extraTime: TimeInterval = 0
    /// When it last began to count; nil while it does not.
    private(set) var startedAt: Date?
    /// What it had counted before `startedAt`.
    private(set) var banked: TimeInterval = 0
    /// Whether this run has been reported as really used (`usedFraction`).
    private(set) var usedMarkReported = false

    /// A countdown that gets this far was timing something, not being tried out.
    static let usedFraction = 0.8

    // MARK: Reading it

    /// What this run counts down from.
    var target: TimeInterval { max(duration + extraTime, 0) }

    /// When the clock turns amber, in seconds left; 0 for never. Never more than half of the
    /// length: a one-minute countdown set to turn at a minute would be amber before it started.
    var amberAt: TimeInterval { min(warnAt, duration / 2) }

    /// There is no run: nothing counted, and not counting.
    var isPristine: Bool { startedAt == nil && banked == 0 }

    /// The clock underneath is going. That of a countdown stopped at zero still is.
    var isActive: Bool { startedAt != nil }

    private var stopsAtZero: Bool { mode == .countdown && !countOvertime }

    /// Everything counted, whether or not it is shown. A `now` before the start counts nothing.
    private func counted(at now: Date) -> TimeInterval {
        guard let startedAt else { return banked }
        return banked + max(now.timeIntervalSince(startedAt), 0)
    }

    /// The time counted, as shown.
    func elapsed(at now: Date) -> TimeInterval {
        stopsAtZero ? min(counted(at: now), target) : counted(at: now)
    }

    /// Whether a countdown has reached zero.
    func isPastZero(at now: Date) -> Bool {
        mode == .countdown && counted(at: now) >= target
    }

    /// Whether it has reached zero and stopped there.
    func isFinished(at now: Date) -> Bool {
        !countOvertime && !isPristine && isPastZero(at: now)
    }

    /// Whether the run may be thrown away: it is paused, or it has run out. One that still counts
    /// is somebody's talk.
    func canReset(at now: Date) -> Bool {
        !isPristine && (!isActive || isPastZero(at: now))
    }

    /// A running countdown is past `usedFraction` of its time.
    func isUsed(at now: Date) -> Bool {
        mode == .countdown && isActive && target > 0 && counted(at: now) >= target * Self.usedFraction
    }

    func phase(at now: Date) -> Phase {
        guard mode == .countdown else { return .normal }
        if isPastZero(at: now) { return .overtime }
        return target - counted(at: now) <= amberAt ? .warning : .normal
    }

    func reading(at now: Date) -> Reading {
        let elapsed = elapsed(at: now)
        guard mode == .countdown else {
            return Reading(text: Self.format(elapsed), phase: .normal, remaining: nil, fractionLeft: nil)
        }
        let remaining = target - elapsed
        let text = if remaining > 0 {
            // Rounded up, so that 5:00 is there to be read at the start and 0:00 is zero.
            Self.format(remaining.rounded(.up))
        } else if remaining > -1 {
            Self.format(0)
        } else {
            "+" + Self.format(-remaining)
        }
        return Reading(
            text: text,
            phase: phase(at: now),
            remaining: remaining,
            fractionLeft: target > 0 ? min(max(remaining / target, 0), 1) : 0
        )
    }

    /// Seconds until the run becomes something else by itself: used, amber, or out of time. Nil
    /// when none of those is ahead.
    func secondsToNextEvent(at now: Date) -> TimeInterval? {
        guard mode == .countdown, isActive else { return nil }
        var moments = [target]
        if amberAt > 0 { moments.append(target - amberAt) }
        if !usedMarkReported { moments.append(target * Self.usedFraction) }
        let counted = counted(at: now)
        return moments.map { $0 - counted }.filter { $0 > 0 }.min()
    }

    // MARK: Changing it

    /// Another mode is another timer.
    mutating func setMode(_ new: Mode) {
        guard new != mode else { return }
        reset()
        mode = new
    }

    mutating func setDuration(_ seconds: TimeInterval) {
        reset()
        duration = max(seconds, 0)
    }

    /// Starts, or goes on after a pause. A countdown that has stopped at zero starts again from
    /// its set length. True when this began a new run.
    @discardableResult
    mutating func start(at now: Date) -> Bool {
        if isFinished(at: now) { reset() }
        guard startedAt == nil else { return false }
        startedAt = now
        return banked == 0
    }

    mutating func pause(at now: Date) {
        banked = counted(at: now)
        startedAt = nil
    }

    mutating func reset() {
        startedAt = nil
        banked = 0
        extraTime = 0
        usedMarkReported = false
    }

    /// Moves what the clock reads by `seconds`, up or down, without stopping it. Before a
    /// countdown has started this is its length.
    mutating func nudge(by seconds: TimeInterval, at now: Date) {
        settle(at: now)
        switch mode {
        case .stopwatch: banked = max(banked + seconds, 0)
        case .countdown where isPristine: duration = max(duration + seconds, 0)
        case .countdown: extraTime = max(extraTime + seconds, -duration)
        }
        if stopsAtZero { banked = min(banked, target) }
    }

    /// Makes the clock read `seconds` at `now`: time left on a countdown, time gone on a
    /// stopwatch. It goes on from there if it was running. Before a countdown has started this
    /// is its length.
    mutating func setReading(_ seconds: TimeInterval, at now: Date) {
        let seconds = max(seconds, 0)
        settle(at: now)
        switch mode {
        case .stopwatch: banked = seconds
        case .countdown where isPristine: duration = seconds
        case .countdown: extraTime = banked + seconds - duration
        }
    }

    /// Banks what has been counted up to now, so that a change to it lands once and at this
    /// moment. What ran on under a countdown stopped at zero was never shown, and is dropped: a
    /// minute added at 0:00 is a whole minute.
    private mutating func settle(at now: Date) {
        guard !isPristine else { return }
        banked = elapsed(at: now)
        if startedAt != nil { startedAt = now }
    }

    mutating func markUsedReported() {
        usedMarkReported = true
    }

    // MARK: Writing it

    /// `m:ss`, or `h:mm:ss` from an hour up, in whole seconds, rounded down.
    static func format(_ seconds: TimeInterval) -> String {
        // `Int(_:)` traps on what it cannot hold, and a clock may not crash.
        let whole = seconds.isFinite ? Int(min(max(seconds, 0), 359_999_999)) : 0
        let (h, m, s) = (whole / 3600, whole / 60 % 60, whole % 60)
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
}
