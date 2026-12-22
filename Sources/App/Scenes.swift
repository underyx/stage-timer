import SwiftUI
import UIKit

// The names of these classes and of the scene configurations are in Info.plist (project.yml) and
// in the sessions that iOS has saved on people's devices. README.md has how a display gets here.

/// The operator's window.
final class ControlSceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private var externalDisplays: AnyObject?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let root = ControlHostingController(rootView: ControlView().environment(TimerModel.shared))
        let window = UIWindow(windowScene: scene)
        window.rootViewController = root
        window.makeKeyAndVisible()
        self.window = window
        // Built with the iOS 27 SDK, an app is offered an external display only for as long as
        // it has registered for one. The role in Info.plist alone leaves the display a mirror.
        if #available(iOS 27.0, *) {
            let configuration = UISceneConfiguration(name: "External")
            configuration.delegateClass = DisplaySceneDelegate.self
            externalDisplays = root.registerSceneAccessory(.externalNonInteractive(sceneConfiguration: configuration))
        }
        #if DEBUG
        demo()
        #endif
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        TimerModel.shared.sceneDidBecomeActive()
    }

    #if DEBUG
    /// `-demo <seconds>` starts a countdown of that length and opens a display window.
    private func demo() {
        let arguments = ProcessInfo.processInfo.arguments
        guard let flag = arguments.firstIndex(of: "-demo"), flag + 1 < arguments.count,
              let seconds = TimeInterval(arguments[flag + 1]) else { return }
        let model = TimerModel.shared
        model.pause()
        model.reset()
        model.duration = seconds
        model.message = "Wrap up"
        model.showMessage = true
        model.showClock = true
        model.start()
        DisplaySceneDelegate.open()
    }
    #endif
}

/// The clock and nothing else: on a whole external display, or in a window that the operator
/// drags to an extended one.
final class DisplaySceneDelegate: UIResponder, UIWindowSceneDelegate {
    static let activityType = "dev.bence.stagetimer.display"

    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        scene.title = "Display"
        let window = UIWindow(windowScene: scene)
        window.rootViewController = DisplayHostingController(rootView: RoomView().environment(TimerModel.shared))
        window.makeKeyAndVisible()
        self.window = window
        TimerModel.shared.displayConnected(
            id: session.persistentIdentifier,
            kind: session.role == .windowExternalDisplayNonInteractive ? .external : .window
        )
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        TimerModel.shared.displayDisconnected(id: scene.session.persistentIdentifier)
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        TimerModel.shared.sceneDidBecomeActive()
    }

    private static var sessions: [UISceneSession] {
        UIApplication.shared.openSessions.filter { $0.configuration.name == "Display" }
    }

    static func open() {
        // One that iOS let go of in the background is brought back, not covered with another.
        UIApplication.shared.requestSceneSessionActivation(
            sessions.first, userActivity: NSUserActivity(activityType: activityType), options: nil
        )
    }

    static func closeWindows() {
        for session in sessions {
            UIApplication.shared.requestSceneSessionDestruction(session, options: nil)
        }
    }
}

/// A stray swipe up from the bottom edge must not put the operator on the home screen in the
/// middle of a talk: the first one only brings out the home indicator.
final class ControlHostingController<Content: View>: UIHostingController<Content> {
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { .bottom }
}

final class DisplayHostingController<Content: View>: UIHostingController<Content> {
    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
}
