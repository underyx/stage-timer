import SwiftUI
import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        Analytics.setup()
        // The device must not lock itself in the middle of a talk. Set again on every activation:
        // the operator's window is not the only scene that can be in front.
        application.isIdleTimerDisabled = true
        return true
    }

    func application(
        _ application: UIApplication,
        configurationForConnecting session: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        if session.role == .windowExternalDisplayNonInteractive {
            return UISceneConfiguration(name: "External", sessionRole: session.role)
        }
        let isDisplay = options.userActivities.contains { $0.activityType == DisplaySceneDelegate.activityType }
        return UISceneConfiguration(name: isDisplay ? "Display" : "Control", sessionRole: session.role)
    }

    /// Windows closed from the app switcher or Stage Manager. This is how UIKit reports a close
    /// when the scene was not connected at the time, and `sceneDidDisconnect` never comes.
    func application(_ application: UIApplication, didDiscardSceneSessions sceneSessions: Set<UISceneSession>) {
        for session in sceneSessions {
            TimerModel.shared.displayDisconnected(id: session.persistentIdentifier)
        }
    }
}

extension TimerModel {
    /// The app's timer, on the real store, analytics and keepalive.
    static let shared = TimerModel(.init(
        store: UserDefaults.standard,
        capture: { Analytics.capture($0, $1) },
        keepalive: { LockKeepalive.set(wanted: $0) }
    ))

    /// A scene came to the front, which is the time to catch up on what went on without the app.
    func sceneDidBecomeActive() {
        UIApplication.shared.isIdleTimerDisabled = true
        pruneDisplays(keeping: Set(UIApplication.shared.openSessions.map(\.persistentIdentifier)))
        resync()
    }
}
