import Foundation
import Testing
#if canImport(StageTimerCore)
@testable import StageTimerCore
#else
@testable import StageTimer
#endif

private let t0 = Date(timeIntervalSinceReferenceDate: 800_000_000)

private final class MemoryStore: KeyValueStore {
    var values: [String: Any] = [:]
    var writes = 0

    func data(forKey defaultName: String) -> Data? { values[defaultName] as? Data }
    func bool(forKey defaultName: String) -> Bool { values[defaultName] as? Bool ?? false }
    func set(_ value: Any?, forKey defaultName: String) {
        values[defaultName] = value
        writes += 1
    }
}

/// A model on a clock the test moves by hand, and a record of what it sends out. `relaunch` makes
/// a second model on the same store, as a new process would.
@MainActor
private final class Rig {
    let store = MemoryStore()
    var now = t0
    var events: [(name: String, properties: [String: Any])] = []
    var keepalive: [Bool] = []
    private(set) lazy var model = makeModel()

    private func makeModel() -> TimerModel {
        TimerModel(.init(
            store: store,
            now: { [unowned self] in now },
            capture: { [unowned self] name, properties in events.append((name, properties)) },
            keepalive: { [unowned self] wanted in keepalive.append(wanted) }
        ))
    }

    func relaunch(after seconds: TimeInterval) -> TimerModel {
        now += seconds
        return makeModel()
    }

    func advance(_ seconds: TimeInterval) {
        now += seconds
        model.resync()
    }

    var text: String { model.reading.text }
    func count(_ name: String) -> Int { events.filter { $0.name == name }.count }
}

@MainActor @Suite struct RunTests {
    @Test func startsPausesAndGoesOn() {
        let rig = Rig()
        #expect(rig.model.isPristine && !rig.model.isRunning)
        rig.model.toggle()
        #expect(rig.model.isRunning)
        rig.advance(10)
        rig.model.toggle()
        rig.advance(100)
        #expect(!rig.model.isRunning && !rig.model.isPristine && rig.text == "4:50")
        rig.model.toggle()
        rig.advance(5)
        #expect(rig.text == "4:45")
    }

    /// The clock goes on while a device sleeps and nothing in the app does. The reading has to be
    /// right before anything has said that the device is awake.
    @Test func aRunGoesOnThroughASleep() {
        let rig = Rig()
        rig.model.duration = 20 * 60
        rig.model.start()
        rig.now += 599.5
        #expect(rig.text == "10:01")

        let stopwatch = Rig()
        stopwatch.model.mode = .stopwatch
        stopwatch.model.start()
        stopwatch.now += 600.5
        #expect(stopwatch.text == "10:00" && stopwatch.model.elapsed == 600.5)
    }

    @Test func catchingUpStartsTheTickersOver() {
        let rig = Rig()
        #expect(rig.model.tickingSince == t0)
        rig.advance(600)
        #expect(rig.model.tickingSince == rig.now)
    }

    @Test func thePhaseMovesOn() {
        let rig = Rig()
        rig.model.start()
        #expect(rig.model.phase == .normal)
        rig.advance(240)
        #expect(rig.model.phase == .warning)
        rig.advance(60)
        #expect(rig.model.phase == .overtime && rig.model.isRunning && !rig.model.isFinished)
        rig.model.nudge(by: 120)
        #expect(rig.model.phase == .normal)
    }

    /// On the real clock, with nothing touched: the wake itself.
    @Test func thePhaseMovesOnByItself() async throws {
        let model = TimerModel(.init(store: MemoryStore()))
        model.duration = 0.4
        model.countOvertime = false
        model.start()
        #expect(model.phase == .normal)
        for _ in 0..<200 where !model.isFinished { try await Task.sleep(for: .milliseconds(20)) }
        #expect(model.isFinished && !model.isRunning)
    }

    @Test func startingAFinishedCountdownIsANewRun() {
        let rig = Rig()
        rig.model.duration = 60
        rig.model.countOvertime = false
        rig.model.start()
        // No wake has run on this clock, and the key must not depend on one.
        rig.now += 61
        rig.model.toggle()
        #expect(rig.model.isRunning && rig.text == "1:00")
        #expect(rig.count("timer_started") == 2)
        rig.advance(90)
        #expect(rig.model.isFinished)
        rig.model.nudge(by: 60)
        #expect(rig.model.isRunning && rig.text == "1:00")
    }

    @Test func theClockTicksWhileThereIsSomethingToDraw() {
        let rig = Rig()
        #expect(rig.model.tickInterval == 60)
        rig.model.showClock = true
        #expect(rig.model.tickInterval == 1)
        rig.model.displayConnected(id: "a", kind: .external)
        rig.model.blackout = true
        #expect(rig.model.tickInterval == 60)
        rig.model.start()
        #expect(rig.model.tickInterval == 0.05)
    }
}

@MainActor @Suite struct ForgivingTests {
    @Test func aRunThatIsCountingCannotBeThrownAway() {
        let rig = Rig()
        rig.model.start()
        rig.advance(30)
        #expect(!rig.model.canReset && rig.model.reset() == false)
        rig.model.mode = .stopwatch
        rig.model.duration = 60
        #expect(rig.model.isRunning && rig.model.mode == .countdown && rig.text == "4:30")
        #expect(rig.count("timer_reset") == 0)
    }

    @Test func aPausedOneCanBeAndTakenBack() {
        let rig = Rig()
        rig.model.start()
        rig.advance(30)
        rig.model.nudge(by: 60)
        rig.model.pause()
        #expect(rig.model.canReset && rig.model.reset())
        #expect(rig.model.isPristine && rig.text == "5:00" && rig.model.canUndoReset)
        rig.advance(20)
        rig.model.undoReset()
        #expect(rig.text == "5:30" && !rig.model.isRunning && !rig.model.canUndoReset)
        #expect(rig.count("timer_reset") == 1 && rig.count("reset_undone") == 1)
    }

    @Test func oneThatRanOutHasGoneOnCountingWhenItIsTakenBack() {
        let rig = Rig()
        rig.model.start()
        rig.advance(310)
        #expect(rig.model.canReset && rig.model.reset())
        rig.advance(5)
        rig.model.undoReset()
        #expect(rig.model.isRunning && rig.text == "+0:15" && rig.model.phase == .overtime)
    }

    @Test func theNextThingDoneEndsTheChanceToTakeItBack() {
        let next: [(TimerModel) -> Void] = [
            { $0.start() }, { $0.duration = 60 }, { $0.mode = .stopwatch }, { $0.setReading(90) },
        ]
        for change in next {
            let rig = Rig()
            rig.model.start()
            rig.advance(1)
            rig.model.pause()
            #expect(rig.model.reset() && rig.model.canUndoReset)
            change(rig.model)
            #expect(!rig.model.canUndoReset)
        }
    }

    @Test func settingsChangedInTheMeantimeStayChanged() {
        let rig = Rig()
        rig.model.start()
        rig.advance(10)
        rig.model.pause()
        rig.model.reset()
        rig.model.warnAt = 30
        rig.model.undoReset()
        #expect(rig.model.warnAt == 30 && rig.text == "4:50")
    }

    @Test func theClockCanBeToldWhatToRead() {
        let rig = Rig()
        rig.model.setReading(600)
        #expect(rig.model.duration == 600 && rig.model.isPristine)
        #expect(rig.count("time_set") == 0, "that was the length")
        rig.model.start()
        rig.advance(45)
        rig.model.setReading(300)
        rig.advance(10)
        #expect(rig.model.isRunning && rig.text == "4:50" && rig.model.duration == 600)
        #expect(rig.count("time_set") == 1)
    }
}

@MainActor @Suite struct MessageTests {
    @Test func writingItDoesNotShowIt() {
        let rig = Rig()
        rig.model.message = "  Wrap up \n"
        #expect(rig.model.message == "Wrap up" && !rig.model.showMessage)
        rig.model.showMessage = true
        rig.model.message = "Questions"
        #expect(rig.model.showMessage)
        #expect(rig.count("message_shown") == 1)
        #expect(rig.events.last?.properties.values.contains { "\($0)".contains("Wrap") } == false, "its words go nowhere")
    }

    @Test func clearingItTakesItOff() {
        let rig = Rig()
        rig.model.message = "Wrap up"
        rig.model.showMessage = true
        rig.model.message = " "
        #expect(!rig.model.showMessage)
        rig.model.showMessage = true
        #expect(!rig.model.showMessage, "there is nothing to show")
    }
}

@MainActor @Suite struct RelaunchTests {
    @Test func aRunningCountdownGoesOn() {
        let rig = Rig()
        rig.model.duration = 600
        rig.model.message = "Wrap up"
        rig.model.showMessage = true
        rig.model.start()
        rig.advance(30)
        rig.model.nudge(by: 60)

        let relaunched = rig.relaunch(after: 90)
        #expect(relaunched.isRunning && relaunched.reading.text == "9:00")
        #expect(relaunched.duration == 600 && relaunched.extraTime == 60)
        #expect(relaunched.message == "Wrap up" && relaunched.showMessage)
        #expect(rig.count("timer_started") == 1, "coming back is not a start")
    }

    @Test func aCountdownThatEndedMeanwhileComesBackFinished() {
        let rig = Rig()
        rig.model.duration = 60
        rig.model.countOvertime = false
        rig.model.start()
        #expect(rig.relaunch(after: 300).isFinished)
        _ = rig.relaunch(after: 10)
        #expect(rig.count("timer_used") == 1)
    }

    @Test func theNextDayStartsCleanWithTheSameSettings() {
        let rig = Rig()
        rig.model.duration = 600
        rig.model.displayConnected(id: "a", kind: .external)
        rig.model.blackout = true
        rig.model.start()
        let nextDay = rig.relaunch(after: 20 * 3600)
        nextDay.displayConnected(id: "a", kind: .external)
        #expect(nextDay.isPristine && nextDay.reading.text == "10:00" && !nextDay.blackout)
    }

    /// The same through the store that the app really has.
    @Test func userDefaultsCarriesIt() throws {
        let suite = "stage-timer-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = TimerModel(.init(store: defaults, now: { t0 }))
        first.duration = 90
        first.keepRunningWhenLocked = true
        first.start()
        let second = TimerModel(.init(store: defaults, now: { t0.addingTimeInterval(30) }))
        #expect(second.isRunning && second.keepRunningWhenLocked && second.reading.text == "1:00")
    }

    @Test func whatCannotBeReadIsIgnored() {
        let rig = Rig()
        rig.store.values[TimerModel.stateKey] = Data("not json".utf8)
        #expect(rig.model.isPristine && rig.model.duration == 300)
    }

    @Test func aChangeThatChangesNothingIsNotSaved() {
        let rig = Rig()
        rig.model.showClock = true
        let writes = rig.store.writes
        rig.model.showClock = true
        rig.model.pause()
        rig.model.reset()
        rig.model.duration = 300
        rig.model.message = ""
        #expect(rig.store.writes == writes)
    }
}

@MainActor @Suite struct ReportingTests {
    @Test func aStartSaysWhatWasStartedAndWhoCouldSeeIt() {
        let rig = Rig()
        rig.model.duration = 90
        rig.model.start()
        rig.advance(5)
        rig.model.pause()
        rig.model.start()
        #expect(rig.count("timer_started") == 1)
        let properties = rig.events[0].properties
        #expect(properties["display"] as? String == "none")
        #expect(properties["mode"] as? String == "countdown")
        #expect(properties["duration_seconds"] as? Int == 90)
    }

    @Test func usedIsReportedOncePerRun() {
        let rig = Rig()
        rig.model.duration = 100
        rig.model.start()
        rig.advance(79)
        #expect(rig.count("timer_used") == 0)
        rig.advance(1)
        rig.advance(50)
        #expect(rig.count("timer_used") == 1)
        rig.model.reset()
        rig.model.start()
        rig.advance(90)
        #expect(rig.count("timer_used") == 2)
    }
}

@MainActor @Suite struct DisplayTests {
    @Test func screensComeAndGo() {
        let rig = Rig()
        rig.model.displayConnected(id: "a", kind: .external)
        rig.model.displayConnected(id: "b", kind: .window)
        rig.model.displayDisconnected(id: "a")
        rig.model.displayDisconnected(id: "never there")
        #expect(rig.events.map(\.name) == ["display_connected", "display_connected", "display_disconnected"])
        #expect(rig.model.displays == ["b": .window])
        rig.model.start()
        #expect(rig.events.last?.properties["display"] as? String == "window")
    }

    @Test func onlyAScreenCanBeBlackedOut() {
        let rig = Rig()
        rig.model.blackout = true
        #expect(!rig.model.canBlackOut && !rig.model.blackout)
        rig.model.displayConnected(id: "a", kind: .external)
        #expect(rig.model.canBlackOut && !rig.model.blackout, "the refused one is not kept for later")
        rig.model.blackout = true
        #expect(rig.model.blackout)
        rig.model.displayDisconnected(id: "a")
        #expect(!rig.model.blackout)
        rig.model.displayConnected(id: "a", kind: .external)
        #expect(rig.model.blackout, "a loose cable does not show the room the clock")
        let relaunched = rig.relaunch(after: 60)
        #expect(!relaunched.blackout)
        relaunched.displayConnected(id: "a", kind: .external)
        #expect(relaunched.blackout)
    }

    @Test func onlyWindowsWhoseSessionIsGoneAreForgotten() {
        let rig = Rig()
        rig.model.displayConnected(id: "screen", kind: .external)
        rig.model.displayConnected(id: "open", kind: .window)
        rig.model.displayConnected(id: "closed", kind: .window)
        rig.model.pruneDisplays(keeping: ["open"])
        #expect(rig.model.displays == ["screen": .external, "open": .window])
    }

    @Test func theKeepaliveIsWantedWithTheSettingOnAndAScreenThere() {
        let rig = Rig()
        rig.model.displayConnected(id: "a", kind: .external)
        #expect(rig.keepalive.last == false)
        rig.model.keepRunningWhenLocked = true
        #expect(rig.keepalive.last == true)
        let told = rig.keepalive.count
        rig.model.resync()
        #expect(rig.keepalive.count == told + 1 && rig.keepalive.last == true, "it is told again")
        rig.model.displayDisconnected(id: "a")
        #expect(rig.keepalive.last == false)
    }
}
