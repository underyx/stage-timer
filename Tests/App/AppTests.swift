import Foundation
import Testing
import UIKit
@testable import StageTimer

/// What only the built app can answer. The timer's behaviour is tested in Tests/Core, which also
/// runs in this bundle; these check the wiring that no compiler looks at, and that the app is
/// able to launch as the test host at all.
@MainActor
struct AppTests {
    /// Info.plist names the scene delegates as strings. Renaming a class compiles, and then
    /// launches to a black screen.
    @Test func everySceneConfigurationNamesADelegateThatExists() throws {
        let manifest = try #require(Bundle.main.object(forInfoDictionaryKey: "UIApplicationSceneManifest") as? [String: Any])
        let roles = try #require(manifest["UISceneConfigurations"] as? [String: [[String: Any]]])
        let configurations = roles.values.flatMap { $0 }
        let names = Set(configurations.compactMap { $0["UISceneConfigurationName"] as? String })
        #expect(names == ["Control", "Display", "External"])
        for configuration in configurations {
            let name = try #require(configuration["UISceneDelegateClassName"] as? String)
            #expect(NSClassFromString(name) != nil, "no class named \(name)")
        }
    }

    /// "Keep running when locked" needs the audio background mode, and the mode needs the option:
    /// a toggle that silently does nothing one way, a declared mode App Review finds unused the
    /// other. `LockKeepalive.isAvailable` and project.yml change together or this fails.
    @Test func theAudioBackgroundModeIsDeclaredExactlyWhenTheKeepaliveShips() {
        let modes = Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String] ?? []
        #expect(modes.contains("audio") == LockKeepalive.isAvailable)
    }

    @Test func theDisplayWindowActivityIsDeclared() {
        let types = Bundle.main.object(forInfoDictionaryKey: "NSUserActivityTypes") as? [String]
        #expect(types?.contains(DisplaySceneDelegate.activityType) == true)
    }

    /// The app's own timer, built on the real store, PostHog and the keepalive.
    @Test func theSharedTimerExistsAndIsReadable() {
        #expect(TimerModel.shared.reading.text.contains(":"))
    }
}

/// The digits are drawn from outlines, so what a `Text` would see to is checked here.
struct DigitsTests {
    private let screen = CGRect(x: 0, y: 0, width: 1280, height: 720)

    private func bounds(_ text: String, widest: String, stacked: Bool = false, in rect: CGRect? = nil) -> CGRect {
        Digits(text: text, widest: widest, stacked: stacked).path(in: rect ?? screen).boundingRect
    }

    @Test(arguments: Array("0123456789"))
    func everyDigitIsThereAndAsTallAsTheOthers(digit: Character) {
        let height = bounds("\(digit)", widest: "00").height
        #expect(abs(height / bounds("8", widest: "00").height - 1) < 0.06)
    }

    /// The size is that of the widest time of the run, so it does not jump at 9:59 or an hour.
    @Test func theSizeStaysThroughARun() {
        for (first, second) in [("10:00", "8:08"), ("1:00:00", "58:58")] {
            let before = bounds(first, widest: first).height
            #expect(abs(bounds(second, widest: first).height / before - 1) < 0.04)
        }
    }

    @Test(arguments: ["5:00", "12:35", "+0:11", "+10:11", "1:29:49", "+1:02:05"], [false, true])
    func itStaysInItsSpaceAndFillsIt(text: String, stacked: Bool) {
        let space = stacked ? CGRect(x: 16, y: 100, width: 361, height: 440) : screen
        let drawn = bounds(text, widest: "5:00", stacked: stacked, in: space)
        #expect(space.insetBy(dx: -2, dy: -8).contains(drawn), "\(drawn)")
        #expect(drawn.width > space.width * 0.5 || drawn.height > space.height * 0.9)
    }

    /// A colon is not a letter: it stands in the middle of the digits.
    @Test func theColonIsCentred() {
        let colon = bounds(":", widest: "0")
        #expect(abs(colon.midY - screen.midY) < 2)
    }

    @Test func aTallSpaceStacks() {
        #expect(Digits.stacks(in: CGSize(width: 361, height: 440)))
        #expect(!Digits.stacks(in: CGSize(width: 1024, height: 768)))
    }
}
