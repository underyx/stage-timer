import XCTest

/// EXPERIMENT ONLY, never merged: lock the simulated device under a running timer for a minute
/// of real time and unlock it, while the app logs what every tick was handed (TickLog).
final class LockExperiment: XCTestCase {
    private func note(_ what: String) {
        guard let file = fopen("/tmp/ticks.log", "a") else { return }
        fputs(String(format: "real=%.3f MARK ui: %@\n", Date().timeIntervalSince1970, what), file)
        fclose(file)
    }

    @MainActor
    private func shot(_ name: String) {
        try? FileManager.default.createDirectory(atPath: "/tmp/exp-shots", withIntermediateDirectories: true)
        let png = XCUIScreen.main.screenshot().pngRepresentation
        FileManager.default.createFile(atPath: "/tmp/exp-shots/\(name).png", contents: png)
        note("screenshot \(name)")
    }

    @MainActor
    func testLockForAMinute() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "3600", "-nowindow"]
        app.launchEnvironment["TICK_LOG"] = "/tmp/ticks.log"
        app.launch()
        note("launched")
        sleep(20)
        shot("0-running")

        let lock = NSSelectorFromString("pressLockButton")
        guard XCUIDevice.shared.responds(to: lock) else {
            note("XCUIDevice does not respond to pressLockButton")
            XCTFail("no lock button")
            return
        }
        note("pressing lock")
        XCUIDevice.shared.perform(lock)
        sleep(5)
        shot("1-locked")
        sleep(60)
        note("pressing home to wake")
        XCUIDevice.shared.press(.home)
        sleep(3)
        shot("2-woken")
        note("pressing home to unlock")
        XCUIDevice.shared.press(.home)
        sleep(4)
        shot("3-after-second-home")
        note("app state \(app.state.rawValue) (4 = running in front)")
        if app.state != .runningForeground {
            note("activating the app")
            app.activate()
            sleep(3)
        }
        shot("4-back")
        sleep(15)
        shot("5-fifteen-seconds-on")
        note("done")
    }
}
