import Foundation
import Testing
#if canImport(StageTimerCore)
@testable import StageTimerCore
#else
@testable import StageTimer
#endif

private let t0 = Date(timeIntervalSinceReferenceDate: 800_000_000)
private func at(_ seconds: TimeInterval) -> Date { t0.addingTimeInterval(seconds) }

private func countdown(_ duration: TimeInterval = 300, overtime: Bool = true, started: Bool = true) -> TimerState {
    var timer = TimerState()
    timer.setDuration(duration)
    timer.countOvertime = overtime
    if started { timer.start(at: t0) }
    return timer
}

private func stopwatch(started: Bool = true) -> TimerState {
    var timer = TimerState()
    timer.setMode(.stopwatch)
    if started { timer.start(at: t0) }
    return timer
}

@Suite struct FormattingTests {
    @Test func hoursAppearFromOneHour() {
        #expect(TimerState.format(0) == "0:00")
        #expect(TimerState.format(59.9) == "0:59")
        #expect(TimerState.format(3599) == "59:59")
        #expect(TimerState.format(3600) == "1:00:00")
        #expect(TimerState.format(3 * 3600 + 7 * 60 + 5) == "3:07:05")
    }

    @Test func nothingMakesItCrashOrGoNegative() {
        for bad in [-5, .nan, .infinity, -.infinity] as [TimeInterval] {
            #expect(TimerState.format(bad) == "0:00")
        }
        #expect(TimerState.format(1e300) == "99999:59:59")
    }
}

@Suite struct CountdownTests {
    @Test func aFreshOneReadsItsLength() {
        let timer = countdown(started: false)
        #expect(timer.isPristine)
        #expect(timer.reading(at: t0) == .init(text: "5:00", phase: .normal, remaining: 300, fractionLeft: 1))
    }

    @Test func aMomentBeforeTheStartCountsNothing() {
        #expect(countdown().reading(at: at(-0.04)).text == "5:00")
        var timer = countdown()
        timer.pause(at: at(-30))
        #expect(timer.elapsed(at: t0) == 0)
    }

    @Test func timeLeftIsRoundedUpSoThatZeroIsZero() {
        let timer = countdown()
        #expect(timer.reading(at: at(0.5)).text == "5:00")
        #expect(timer.reading(at: at(1)).text == "4:59")
        #expect(timer.reading(at: at(299.5)).text == "0:01")
        #expect(timer.reading(at: at(300)).text == "0:00")
        #expect(timer.reading(at: at(75)).fractionLeft == 0.75)
    }

    @Test func pastZeroItCountsUp() {
        let timer = countdown()
        let zero = timer.reading(at: at(300))
        #expect(zero.phase == .overtime && zero.remaining == 0 && zero.fractionLeft == 0)
        #expect(timer.reading(at: at(300.5)).text == "0:00")
        #expect(timer.reading(at: at(301)).text == "+0:01")
        #expect(timer.reading(at: at(301)).remaining == -1)
        #expect(timer.reading(at: at(300 + 3725)).text == "+1:02:05")
    }

    @Test func itTurnsAmberAtItsMark() {
        var timer = countdown()
        #expect(timer.reading(at: at(239.5)).phase == .normal)
        #expect(timer.reading(at: at(240)).phase == .warning)
        timer.warnAt = 0
        #expect(timer.reading(at: at(299)).phase == .normal)
    }

    @Test func aShortOneTurnsAmberHalfwayAndNotBeforeItStarts() {
        let timer = countdown(60)
        #expect(timer.warnAt == 60 && timer.amberAt == 30)
        #expect(timer.reading(at: t0).phase == .normal)
        #expect(timer.reading(at: at(30)).phase == .warning)
    }

    @Test func pauseAndStartAgain() {
        var timer = countdown(started: false)
        #expect(timer.start(at: t0) == true)
        #expect(timer.start(at: at(5)) == false, "already running")
        timer.pause(at: at(10))
        #expect(timer.elapsed(at: at(500)) == 10)
        #expect(timer.start(at: at(100)) == false, "the same run")
        #expect(timer.elapsed(at: at(105)) == 15)
    }

    @Test func aResetKeepsTheSettings() {
        var timer = countdown(120, overtime: false)
        timer.warnAt = 30
        timer.nudge(by: 60, at: at(10))
        timer.reset()
        #expect(timer.isPristine && timer.target == 120)
        #expect(timer.warnAt == 30 && !timer.countOvertime)
    }

    @Test func onlyARunThatNoLongerMattersCanBeReset() {
        #expect(!countdown(started: false).canReset(at: t0), "there is no run")
        #expect(!countdown().canReset(at: at(299)))
        #expect(countdown().canReset(at: at(300)))
        #expect(countdown(overtime: false).canReset(at: at(400)))
        var paused = countdown()
        paused.pause(at: at(10))
        #expect(paused.canReset(at: at(11)))
        #expect(!stopwatch().canReset(at: at(9999)))
    }
}

@Suite struct StoppingAtZeroTests {
    @Test func itStopsThere() {
        let timer = countdown(overtime: false)
        #expect(!timer.isFinished(at: at(299.5)))
        #expect(timer.isFinished(at: at(300)))
        let later = timer.reading(at: at(1000))
        #expect(later.text == "0:00" && later.phase == .overtime && later.remaining == 0)
        #expect(!countdown(overtime: false, started: false).isFinished(at: at(1000)))
    }

    @Test func startingItAgainIsANewRunOfTheSetLength() {
        var timer = countdown(overtime: false)
        timer.nudge(by: 60, at: at(10))
        #expect(timer.start(at: at(400)) == true)
        #expect(timer.reading(at: at(401)).text == "4:59")
    }

    @Test func countingOvertimeAfterAllShowsHowLateItIs() {
        var timer = countdown(overtime: false)
        timer.countOvertime = true
        #expect(timer.reading(at: at(420)).text == "+2:00")
    }

    @Test func aMinuteAddedAtZeroIsAWholeMinute() {
        var running = countdown(overtime: false)
        running.nudge(by: 60, at: at(340))
        #expect(running.reading(at: at(340)).text == "1:00")
        #expect(running.reading(at: at(370)).text == "0:30")

        var paused = countdown(overtime: false)
        paused.pause(at: at(320))
        paused.nudge(by: 60, at: at(900))
        #expect(paused.reading(at: at(900)).text == "1:00")
    }

    @Test func takingOffMoreThanIsLeftFinishesIt() {
        var timer = countdown(90, overtime: false)
        timer.nudge(by: -60, at: at(45))
        #expect(timer.isFinished(at: at(45)))
        timer.nudge(by: 10, at: at(50))
        #expect(timer.reading(at: at(50)).text == "0:10")
    }
}

@Suite struct CorrectingTests {
    @Test func beforeTheStartItIsTheLength() {
        var timer = countdown(started: false)
        timer.nudge(by: 30, at: t0)
        #expect(timer.duration == 330 && timer.extraTime == 0)
        timer.nudge(by: -1000, at: t0)
        #expect(timer.duration == 0)
        timer.setReading(1500, at: t0)
        #expect(timer.duration == 1500 && timer.isPristine)
    }

    @Test func aNudgeIsForThisRunOnly() {
        var timer = countdown()
        timer.nudge(by: 60, at: at(100))
        #expect(timer.isActive && timer.duration == 300 && timer.extraTime == 60)
        #expect(timer.reading(at: at(100)).text == "4:20")
        timer.reset()
        #expect(timer.reading(at: at(200)).text == "5:00")
    }

    @Test func takingOffMoreThanIsLeftIsOvertime() {
        var timer = countdown(120)
        timer.nudge(by: -60, at: at(90))
        #expect(timer.reading(at: at(90)).text == "+0:30")
        timer.nudge(by: -600, at: at(90))
        #expect(timer.target == 0)
    }

    @Test func aRunCanBeToldWhatItShouldRead() {
        var timer = countdown(1200)
        timer.setReading(720, at: at(75.5))
        #expect(timer.reading(at: at(75.5)).text == "12:00")
        #expect(timer.reading(at: at(135.5)).text == "11:00", "it goes on from there")
        #expect(timer.duration == 1200)

        // From overtime, and from a stop at zero.
        timer.setReading(60, at: at(5000))
        #expect(timer.reading(at: at(5000)).text == "1:00")
        var stopped = countdown(overtime: false)
        stopped.setReading(60, at: at(900))
        #expect(stopped.reading(at: at(900)).text == "1:00")
        #expect(stopped.reading(at: at(910)).text == "0:50")
    }
}

@Suite struct StopwatchTests {
    @Test func itCountsUpAndHasNothingElseToSay() {
        #expect(stopwatch().reading(at: at(61.5)) == .init(text: "1:01", phase: .normal, remaining: nil, fractionLeft: nil))
        #expect(!stopwatch().isUsed(at: at(10_000)))
        #expect(stopwatch().secondsToNextEvent(at: at(10)) == nil)
    }

    @Test func changingTheModeStartsOver() {
        var timer = countdown()
        timer.setMode(.countdown)
        #expect(timer.isActive, "the mode it has already is no change")
        timer.setMode(.stopwatch)
        #expect(timer.isPristine)
    }

    @Test func oneStartedLateCanBeToldTheTime() {
        var running = stopwatch()
        running.setReading(600, at: at(5))
        #expect(running.reading(at: at(15)).text == "10:10")

        var waiting = stopwatch(started: false)
        waiting.setReading(90, at: t0)
        #expect(!waiting.isActive && !waiting.isPristine)
        #expect(waiting.reading(at: at(999)).text == "1:30")
    }

    @Test func nudgesLandOnceAndStopAtZero() {
        var timer = stopwatch()
        timer.nudge(by: 60, at: at(30))
        timer.nudge(by: -10, at: at(31))
        #expect(timer.elapsed(at: at(31)) == 81)
        timer.nudge(by: -600, at: at(40))
        #expect(timer.reading(at: at(45)).text == "0:05", "and it keeps running")
    }
}

@Suite struct EventTests {
    @Test func usedIsEightyPercentOfARunningCountdown() {
        #expect(!countdown(100).isUsed(at: at(79)))
        #expect(countdown(100).isUsed(at: at(80)))
        var paused = countdown(100)
        paused.pause(at: at(90))
        #expect(!paused.isUsed(at: at(90)))
        #expect(!countdown(0).isUsed(at: at(10)))
    }

    @Test func everyMomentAheadIsWaitedForInTurn() {
        var timer = countdown(200)
        #expect(timer.amberAt == 60)
        #expect(timer.secondsToNextEvent(at: at(100)) == 40, "amber")
        #expect(timer.secondsToNextEvent(at: at(140)) == 20, "used")
        timer.markUsedReported()
        #expect(timer.secondsToNextEvent(at: at(140)) == 60, "out of time")
        #expect(timer.secondsToNextEvent(at: at(200)) == nil)
        timer.pause(at: at(150))
        #expect(timer.secondsToNextEvent(at: at(150)) == nil)
    }
}
