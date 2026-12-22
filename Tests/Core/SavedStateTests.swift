import Foundation
import Testing
#if canImport(StageTimerCore)
@testable import StageTimerCore
#else
@testable import StageTimer
#endif

private let t0 = Date(timeIntervalSinceReferenceDate: 800_000_000)

/// What 1.2 (13) has in its store in the middle of an event. Builds since 1.2 (9) write this.
private let stored = Data("""
{"savedAt":800000000,"timer":{"mode":"countdown","duration":600,"warnAt":120,"countOvertime":false,\
"extraTime":60,"startedAt":800000000,"banked":0,"usedMarkReported":true},"message":"Wrap up",\
"showMessage":true,"showClock":true,"blackout":true}
""".utf8)

@Suite struct SavedStateTests {
    private func midShow() throws -> SavedState {
        try JSONDecoder().decode(SavedState.self, from: stored)
    }

    @Test func whatEarlierVersionsSavedIsStillRead() throws {
        let state = try midShow()
        #expect(state.savedAt == t0)
        #expect(state.timer.mode == .countdown && state.timer.duration == 600 && state.timer.target == 660)
        #expect(state.timer.warnAt == 120 && !state.timer.countOvertime && state.timer.usedMarkReported)
        #expect(state.timer.reading(at: t0.addingTimeInterval(60)).text == "10:00")
        #expect(state.message == "Wrap up" && state.showMessage && state.showClock && state.blackout)
    }

    /// Both ways: what this version writes has the keys that the last one reads.
    @Test func theKeysAreTheSameOnesItWrites() throws {
        let written = try JSONEncoder().encode(midShow())
        let before = try #require(JSONSerialization.jsonObject(with: stored) as? NSDictionary)
        let after = try #require(JSONSerialization.jsonObject(with: written) as? NSDictionary)
        #expect(before == after)
    }

    @Test func aRecentSessionComesBackWhole() throws {
        let state = try midShow()
        #expect(state.restored(at: t0.addingTimeInterval(SavedState.sessionLifetime)) == state)
        #expect(state.restored(at: t0.addingTimeInterval(-30)) == state, "a clock may drift a little")
    }

    @Test(arguments: [SavedState.sessionLifetime + 1, -3600])
    func anOldOneKeepsItsSettingsOnly(age: TimeInterval) throws {
        let state = try midShow().restored(at: t0.addingTimeInterval(age))
        #expect(state.timer.isPristine && state.timer.extraTime == 0 && !state.timer.usedMarkReported)
        #expect(!state.showMessage && !state.blackout)
        #expect(state.timer.duration == 600 && state.timer.warnAt == 120 && !state.timer.countOvertime)
        #expect(state.message == "Wrap up" && state.showClock)
    }

    @Test func aPausedTimeIsKeptHoweverOld() throws {
        var state = try midShow()
        state.timer.pause(at: t0.addingTimeInterval(90))
        #expect(state.restored(at: t0.addingTimeInterval(3 * 24 * 3600)).timer == state.timer)
    }

    @Test func whatCannotBeReadIsRefused() {
        #expect((try? JSONDecoder().decode(SavedState.self, from: Data("{}".utf8))) == nil)
        #expect((try? JSONDecoder().decode(SavedState.self, from: Data("junk".utf8))) == nil)
    }
}

@Suite struct DisplayKindTests {
    @Test func aWholeDisplayCountsBeforeAWindow() {
        #expect(DisplayKind.audience(of: [:]) == "none")
        #expect(DisplayKind.audience(of: ["a": .window]) == "window")
        #expect(DisplayKind.audience(of: ["a": .window, "b": .external]) == "external")
    }
}
