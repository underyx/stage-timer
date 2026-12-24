import SwiftUI
import Testing
import UIKit
@testable import StageTimer

#if targetEnvironment(simulator)

/// Draws the real views, in the states a talk goes through, into `build/screenshots/`.
///
/// Nothing is compared, so these cannot fail on a pixel: the pictures are for whoever reviews the
/// change, and CI uploads the folder. Most of this app is written where there is no simulator.
///
/// A still is of a stopped clock (`stopped`), so its time is the same in every part of it however
/// long it takes to draw. A still cannot show how something moves, so what moves is filmed, on a
/// clock that runs (`running`): `motion/` has a folder of frames for each film.
///
/// The sizes are the devices' and not the simulator's: the views are laid out from the size they
/// are given.
@MainActor
@Suite(.serialized)
struct ScreenshotTests {
    // MARK: A phone

    @Test func phoneBeforeAStart() async throws {
        try await shoot("phone-01-ready", .phone, ControlView().environment(stopped()))
        try await shoot("phone-02-ready-stopwatch", .phone, ControlView().environment(stopped(.stopwatch)))
        let far = stopped(length: 45 * 60) { $0.message = "Wrap up" }
        try await shoot("phone-03-ready-45", .phone, ControlView().environment(far))
    }

    @Test func phoneDuringARun() async throws {
        let running = stopped(length: 20 * 60, elapsed: 7 * 60 + 25.5) { $0.displayConnected(id: "shot", kind: .external) }
        try await shoot("phone-04-running", .phone, ControlView().environment(running))
        let amber = stopped(elapsed: 4 * 60 + 23.5) {
            $0.message = "Wrap up"
            $0.showMessage = true
            $0.displayConnected(id: "shot", kind: .external)
        }
        try await shoot("phone-05-amber-message", .phone, ControlView().environment(amber))
        let over = stopped(elapsed: 5 * 60 + 11.5)
        try await shoot("phone-06-overtime", .phone, ControlView().environment(over))
        let long = stopped(length: 90 * 60, elapsed: 10.5)
        try await shoot("phone-07-hours", .phone, ControlView().environment(long))
        let watch = stopped(.stopwatch, elapsed: 12 * 60 + 34.5)
        try await shoot("phone-08-stopwatch", .phone, ControlView().environment(watch))
    }

    @Test func phoneAtRest() async throws {
        let paused = stopped(length: 10 * 60, elapsed: 3 * 60 + 12.5) {
            $0.nudge(by: 60)
            $0.pause()
        }
        try await shoot("phone-09-paused", .phone, ControlView().environment(paused))
        paused.reset()
        try await shoot("phone-10-reset-undo", .phone, ControlView().environment(paused))
        let finished = stopped(length: 60, elapsed: 75) { $0.countOvertime = false }
        try await shoot("phone-11-finished", .phone, ControlView().environment(finished))
        let dark = stopped(elapsed: 100.5) {
            $0.displayConnected(id: "shot", kind: .external)
            $0.blackout = true
        }
        try await shoot("phone-12-blacked-out", .phone, ControlView().environment(dark))
    }

    /// The device as the screen.
    @Test func phoneGivenOverToTheClock() async throws {
        let running = stopped(length: 20 * 60, elapsed: 7 * 60 + 25.5) { $0.showClock = true }
        try await shoot("full-phone", .phone, ControlView(fillsDevice: true).environment(running))
        try await shoot("full-phone-landscape", .phoneLandscape, ControlView(fillsDevice: true).environment(running))
        let over = stopped(elapsed: 5 * 60 + 11.5) {
            $0.message = "Wrap up"
            $0.showMessage = true
        }
        try await shoot("full-phone-overtime", .phone, ControlView(fillsDevice: true).environment(over))
        try await shoot("full-ipad-landscape", .tabletLandscape, ControlView(fillsDevice: true).environment(running))
    }

    /// A sheet is put up by the system over a whole window, so these are of the simulator's own
    /// screen.
    @Test func sheets() async throws {
        func over(_ model: TimerModel, _ sheet: ControlSheet) -> some View {
            ControlView()
                .sheet(isPresented: .constant(true)) { SheetContent(sheet: sheet).environment(model) }
                .environment(model)
        }
        try await shootWindow("sheet-length", over(stopped(), .time))
        try await shootWindow("sheet-time-left", over(stopped(length: 20 * 60, elapsed: 445.5), .time))
        try await shootWindow("sheet-message", over(stopped(), .message))
        try await shootWindow("sheet-settings", over(stopped(), .settings))
    }

    /// iOS 17 and 18 have no Liquid Glass, and no simulator in CI runs them.
    @Test func withoutGlass() async throws {
        Glass.isOn = false
        defer { Glass.isOn = true }
        let running = stopped(length: 20 * 60, elapsed: 7 * 60 + 25.5) { $0.message = "Wrap up" }
        try await shoot("flat-phone-ready", Device.phone.plain, ControlView().environment(stopped()))
        try await shoot("flat-phone-running", Device.phone.plain, ControlView().environment(running))
    }

    // MARK: Other sizes

    @Test func otherSizes() async throws {
        let running = stopped(length: 20 * 60, elapsed: 7 * 60 + 25.5) {
            $0.message = "5 minutes left"
            $0.displayConnected(id: "shot", kind: .external)
        }
        try await shoot("small-phone-ready", .smallPhone, ControlView().environment(stopped()))
        try await shoot("small-phone-running", .smallPhone, ControlView().environment(running))
        try await shoot("phone-landscape-ready", .phoneLandscape, ControlView().environment(stopped()))
        try await shoot("phone-landscape-running", .phoneLandscape, ControlView().environment(running))
        try await shoot("ipad-landscape-ready", .tabletLandscape, ControlView().environment(stopped()))
        try await shoot("ipad-landscape-running", .tabletLandscape, ControlView().environment(running))
        try await shoot("ipad-portrait-running", .tabletPortrait, ControlView().environment(running))
        let amber = stopped(elapsed: 4 * 60 + 23.5) {
            $0.message = "Wrap up"
            $0.showMessage = true
            $0.displayConnected(id: "shot", kind: .external)
        }
        try await shoot("ipad-landscape-amber-message", .tabletLandscape, ControlView().environment(amber))
    }

    // MARK: What the room sees

    @Test func screen() async throws {
        let running = stopped(length: 20 * 60, elapsed: 7 * 60 + 25.5) { $0.showClock = true }
        try await shoot("screen-1-running", .screen, RoomView().environment(running))
        let short = stopped(elapsed: 40.5) { $0.showClock = true }
        try await shoot("screen-2-short", .screen, RoomView().environment(short))
        let message = stopped(elapsed: 4 * 60 + 23.5) {
            $0.message = "Wrap up"
            $0.showMessage = true
        }
        try await shoot("screen-3-amber-message", .screen, RoomView().environment(message))
        try await shoot("screen-4-overtime", .screen, RoomView().environment(stopped(elapsed: 5 * 60 + 11.5)))
        let long = stopped(length: 90 * 60, elapsed: 10.5) {
            $0.showClock = true
            $0.message = "Please repeat the questions for the people who are watching from home"
            $0.showMessage = true
        }
        try await shoot("screen-5-hours-long-message", .screen, RoomView().environment(long))
        let square = Device(size: CGSize(width: 1024, height: 768), scale: 1, glass: false)
        try await shoot("screen-6-four-by-three", square, RoomView().environment(running))
        try await shoot("screen-7-stopwatch", .screen, RoomView().environment(stopped(.stopwatch, elapsed: 754.5)))
    }

    // MARK: The App Store's pictures

    /// The listing's screenshots at the sizes App Store Connect asks for (an iPhone of 6.9
    /// inches, an iPad of 13), with the status bar and home indicator that a window in a test
    /// does not have.
    @Test func store() async throws {
        let running = stopped(length: 20 * 60, elapsed: 7 * 60 + 25.5) { $0.displayConnected(id: "shot", kind: .external) }
        let message = stopped(length: 20 * 60, elapsed: 15 * 60 + 0.5) {
            $0.message = "5 minutes left"
            $0.showMessage = true
            $0.displayConnected(id: "shot", kind: .external)
        }
        let amber = stopped(length: 10 * 60, elapsed: 9 * 60 + 15.5) { $0.displayConnected(id: "shot", kind: .external) }
        let over = stopped(length: 10 * 60, elapsed: 10 * 60 + 42.5) { $0.displayConnected(id: "shot", kind: .external) }
        for (name, model) in [("1-running", running), ("2-message", message), ("3-last-minute", amber), ("4-overtime", over)] {
            try await shoot("store/iphone-" + name, .storePhone, StoreChrome(tablet: false) { ControlView() }.environment(model))
            try await shoot("store/ipad-" + name, .storeTablet, StoreChrome(tablet: true) { ControlView() }.environment(model))
        }
        try await shoot("store/iphone-5-full", .storePhone, ControlView(fillsDevice: true).environment(running))
        try await shoot("store/ipad-5-screen", Device.storeTablet.plain, RoomView().environment(message))
    }

    // MARK: How it moves

    @Test func givingTheDeviceToTheClock() async throws {
        let model = running(length: 20 * 60, elapsed: 30.5)
        let finger = Finger()
        try await film("fill-on", Device.phone.plain, Tapped(finger: finger).environment(model), slowed: 8) { finger.taps += 1 }
        let pad = running(length: 20 * 60, elapsed: 30.5)
        try await film("ipad-fill-on", Device.tabletLandscape.plain, Tapped(finger: finger).environment(pad), slowed: 8) { finger.taps += 1 }
    }

    /// The message is on through all of this: its bar and its words have to grow as one thing.
    @Test func givingTheDeviceToTheClockWithAMessage() async throws {
        let films: [(name: String, device: Device, message: String)] = [
            ("message-fill", .phone, "Wrap up"),
            ("ipad-message-fill", .tabletLandscape, "Wrap up"),
            ("ipad-long-message-fill", .tabletLandscape, "Five minutes left, then we take questions from the room and from the stream"),
        ]
        for (name, device, message) in films {
            for fills in [true, false] {
                let model = running(length: 20 * 60, elapsed: 30.5) {
                    $0.message = message
                    $0.showMessage = true
                }
                let finger = Finger()
                let view = Tapped(finger: finger, fillsDevice: !fills).environment(model)
                try await film(name + (fills ? "-on" : "-off"), device.plain, view, slowed: 8) { finger.taps += 1 }
            }
        }
    }

    @Test func startingAndResetting() async throws {
        let model = running()
        try await film("start", Device.phone.plain, ControlView().environment(model), slowed: 8) { model.start() }
        model.pause()
        try await film("reset", Device.phone.plain, ControlView().environment(model), slowed: 8) { model.reset() }
        let mode = running()
        try await film("mode-to-stopwatch", Device.phone.plain, ControlView().environment(mode), slowed: 8) { mode.mode = .stopwatch }
    }

    @Test func showingAMessageAndBlackingOut() async throws {
        let model = running(elapsed: 30.5) { $0.message = "Wrap up" }
        try await film("message-on", Device.phone.plain, ControlView().environment(model), slowed: 8) { model.showMessage = true }
        let room = running(length: 20 * 60, elapsed: 30.5) {
            $0.message = "5 minutes left"
            $0.displayConnected(id: "shot", kind: .external)
        }
        try await film("screen-message-on", .screen, RoomView().environment(room)) { room.showMessage = true }
        try await film("screen-message-off", .screen, RoomView().environment(room)) { room.showMessage = false }
        try await film("screen-blackout-on", .screen, RoomView().environment(room)) { room.blackout = true }
    }

    /// The moments at which the clock changes by itself. The film changes nothing: the time gets
    /// there a second or two in, and these colours follow the time, at its own pace.
    @Test func runningOut() async throws {
        let amber = running(elapsed: 4 * 60 - 3)
        try await film("screen-into-amber", .screen, RoomView().environment(amber), for: .seconds(4)) {}
        let red = running(elapsed: 5 * 60 - 3)
        try await film("screen-into-overtime", .screen, RoomView().environment(red), for: .seconds(6)) {}
        // The plus comes a second after zero, and the digits make room for it.
        for (name, view) in [("phone-plus", AnyView(ControlView())), ("full-phone-plus", AnyView(ControlView(fillsDevice: true)))] {
            let over = running(elapsed: 5 * 60 - 1)
            try await film(name, Device.phone.plain, view.environment(over), for: .seconds(7), slowed: 8) {}
        }
        // 10:00 is a digit wider than the 9:59 that follows it.
        let tens = running(length: 10 * 60)
        try await film("screen-ten-to-nine", .screen, RoomView().environment(tens), for: .seconds(2)) { tens.start() }
    }

    // MARK: The screen after the device slept

    /// A sleep moves the clock on under a running timer while nothing in the app runs, and the
    /// screen then has to show the time that really passed. A test cannot put a simulator to
    /// sleep, so it does to the timer's clock what a sleep does: with the view already up, the
    /// clock goes ten minutes on. The dates that a `TimelineView` hands its content stay where
    /// they were, and a view that draws the timer for those shows it ten minutes behind, as every
    /// build up to 1.2 (12) did here.
    ///
    /// Three screens in one picture, so that they are drawn in the same moment: a timer started
    /// ten and a half minutes ago, the one that slept through ten of its ten and a half, and one
    /// started half a minute ago. The first two must read the same. The third is ten minutes
    /// behind them, and is there to show that the comparison can tell.
    @Test func theScreenFollowsAClockThatMovedOnWhileNothingRan() async throws {
        let awake = running(length: 3600, elapsed: 630.5)
        let behind = running(length: 3600, elapsed: 30.5)
        let clock = Skew()
        let slept = TimerModel(.init(store: BlankStore(), now: { Date().addingTimeInterval(clock.seconds) }))
        slept.duration = 3600
        clock.seconds = -30.5
        slept.start()
        clock.seconds = 0
        slept.resync()

        let screens = HStack(spacing: 0) {
            RoomView().environment(awake)
            RoomView().environment(slept)
            RoomView().environment(behind)
        }
        let device = Device(size: CGSize(width: 3 * 640, height: 360), scale: 1, glass: false)
        let (window, canvas) = try await mount(device, screens)
        clock.seconds = 600
        slept.resync()
        try await Task.sleep(for: .milliseconds(400))
        var image = await picture(of: canvas, device)
        // The three are started and read a moment apart, so now and then a second turns over
        // between two of them. It cannot do so twice running.
        if try share(of: image, where: 0, differsFrom: 1) > 0.002 {
            try await Task.sleep(for: .milliseconds(300))
            image = await picture(of: canvas, device)
        }
        strike(window)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try #require(image.pngData()).write(to: folder.appendingPathComponent("screen-after-sleep.png"))

        #expect(try share(of: image, where: 0, differsFrom: 1) <= 0.002, "the timer that slept is not drawn for the time that passed")
        #expect(try share(of: image, where: 0, differsFrom: 2) > 0.01, "ten minutes apart looked the same: the comparison sees nothing")
    }
}

/// How much of one screen in a picture of three side by side differs from another: the share of
/// its pixels that are on in one and off in the other. Two screens showing the same time are not
/// the same picture: the digits sit a fraction of a pixel apart, and one pixel in two hundred, all
/// on the digits' edges, came out up to 50 of 255 lighter or darker (CI run 48555336941). Half
/// the range is the line, which nothing but a different shape crosses: none did there, and 4,919
/// pixels did between 49:28 and 59:28, two in a hundred.
@MainActor
private func share(of image: UIImage, where first: Int, differsFrom second: Int) throws -> Double {
    let source = try #require(image.cgImage)
    let width = source.width, height = source.height, column = width / 3
    var pixels = [UInt8](repeating: 0, count: width * height * 4)
    let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
        guard let context = CGContext(
            data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return false }
        context.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
        return true
    }
    try #require(drawn, "the picture could not be read")
    var differing = 0, lit = 0
    for y in 0..<height {
        for x in 0..<column {
            let a = (y * width + first * column + x) * 4, b = (y * width + second * column + x) * 4
            if pixels[a] > 128 { lit += 1 }
            if (0..<3).contains(where: { abs(Int(pixels[a + $0]) - Int(pixels[b + $0])) > 128 }) { differing += 1 }
        }
    }
    // Two black screens are the same too.
    try #require(Double(lit) / Double(column * height) > 0.02, "screen \(first) has no digits on it")
    return Double(differing) / Double(column * height)
}

// MARK: - A timer in a given state

private final class BlankStore: KeyValueStore {
    func data(forKey defaultName: String) -> Data? { nil }
    func bool(forKey defaultName: String) -> Bool { false }
    func set(_ value: Any?, forKey defaultName: String) {}
}

@MainActor
private final class Skew {
    var seconds: TimeInterval = 0
}

/// A timer that saves nowhere and reports nothing, started `elapsed` ago on a clock that then
/// stands still. `configure` is called last, on the timer as it will be drawn.
@MainActor
private func stopped(
    _ mode: TimerModel.Mode = .countdown,
    length: TimeInterval = 5 * 60,
    elapsed: TimeInterval? = nil,
    _ configure: (TimerModel) -> Void = { _ in }
) -> TimerModel {
    // The time that the status bar says in the store's pictures.
    let now = Calendar.current.date(bySettingHour: 9, minute: 41, second: 20, of: Date()) ?? Date()
    return make(mode, length: length, elapsed: elapsed, clock: { now }, configure)
}

/// The same on the real clock, for a film.
@MainActor
private func running(
    length: TimeInterval = 5 * 60,
    elapsed: TimeInterval? = nil,
    _ configure: (TimerModel) -> Void = { _ in }
) -> TimerModel {
    make(.countdown, length: length, elapsed: elapsed, clock: { Date() }, configure)
}

@MainActor
private func make(
    _ mode: TimerModel.Mode, length: TimeInterval, elapsed: TimeInterval?,
    clock: @escaping @MainActor () -> Date, _ configure: (TimerModel) -> Void
) -> TimerModel {
    let skew = Skew()
    let model = TimerModel(.init(store: BlankStore(), now: { clock().addingTimeInterval(skew.seconds) }))
    model.mode = mode
    model.duration = length
    if let elapsed {
        skew.seconds = -elapsed
        model.start()
        skew.seconds = 0
        model.resync()
    }
    configure(model)
    return model
}

/// Taps the clock. Whether it has the device is the control view's own state, so the film presses
/// what a keyboard's `f` presses.
@MainActor @Observable
private final class Finger {
    var taps = 0
}

private struct Tapped: View {
    var finger: Finger
    var fillsDevice = false

    var body: some View {
        ControlView(fillsDevice: fillsDevice, taps: finger.taps)
    }
}

// MARK: - Drawing

/// The window a picture is taken of: a size in points and the safe area a device has there.
private struct Device {
    var size: CGSize
    var safeArea = EdgeInsets()
    var scale: CGFloat = 2
    /// Whether to take the trouble that Liquid Glass needs to be drawn truly (`picture`).
    var glass = true

    var plain: Device {
        var device = self
        device.glass = false
        return device
    }

    static let phone = Device(size: CGSize(width: 393, height: 852), safeArea: EdgeInsets(top: 59, leading: 0, bottom: 34, trailing: 0))
    static let phoneLandscape = Device(size: CGSize(width: 852, height: 393), safeArea: EdgeInsets(top: 0, leading: 59, bottom: 21, trailing: 59))
    static let smallPhone = Device(size: CGSize(width: 375, height: 667), safeArea: EdgeInsets(top: 20, leading: 0, bottom: 0, trailing: 0))
    static let tabletLandscape = Device(size: CGSize(width: 1180, height: 820), safeArea: EdgeInsets(top: 24, leading: 0, bottom: 20, trailing: 0), scale: 1)
    static let tabletPortrait = Device(size: CGSize(width: 820, height: 1180), safeArea: EdgeInsets(top: 24, leading: 0, bottom: 20, trailing: 0), scale: 1)
    static let screen = Device(size: CGSize(width: 1280, height: 720), scale: 1, glass: false)
    /// 1320 x 2868, the 6.9 inch iPhone.
    static let storePhone = Device(size: CGSize(width: 440, height: 956), safeArea: EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0), scale: 3)
    /// 2752 x 2064, the 13 inch iPad on its side.
    static let storeTablet = Device(size: CGSize(width: 1376, height: 1032), safeArea: EdgeInsets(top: 24, leading: 0, bottom: 20, trailing: 0), scale: 2)
}

private let folder = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("build/screenshots", isDirectory: true)

@MainActor
private func activeScene() async throws -> UIWindowScene {
    var scenes: [UIWindowScene] { UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene } }
    // The tests can start before the app's first scene is in front, and a scene that is not
    // draws nothing.
    for _ in 0..<100 {
        if let scene = scenes.first(where: { $0.activationState == .foregroundActive }) { return scene }
        try await Task.sleep(for: .milliseconds(100))
    }
    return try #require(scenes.first, "the app has no window scene to draw in")
}

/// How much larger than the view its window is, so that the view can be moved about in it.
private let margin: CGFloat = 120

/// How near the edge of the simulator's screen a view's glass is still trusted.
private let fringe: CGFloat = 24

/// The part of a window that is on the simulator's screen and clear of its status bar and home
/// bar. Liquid Glass is drawn from what is behind it on the screen: past the screen's edge it is
/// given the edge's last column of pixels instead, and a key there showed a band of the key
/// beside it. So a view larger than this is moved through it and drawn a part at a time.
@MainActor
private func onScreen(in window: UIWindow) -> CGRect {
    let screen = window.windowScene?.screen.bounds ?? window.bounds
    let top = max(window.safeAreaInsets.top, 24).rounded(.up)
    return CGRect(x: 0, y: top, width: screen.width.rounded(.down), height: (screen.height - top - 40).rounded(.down))
}

/// Puts a view up in a window and waits for it to settle. The view is given the device's size
/// and safe area and none of the simulator's own, so it is laid out the same wherever in the
/// window it is moved to.
@MainActor
private func mount(_ device: Device, _ view: some View) async throws -> (window: UIWindow, canvas: UIView) {
    let scene = try await activeScene()
    let window = UIWindow(windowScene: scene)
    window.frame = CGRect(origin: .zero, size: CGSize(width: device.size.width + 2 * margin, height: device.size.height + 2 * margin))
    window.backgroundColor = .black
    window.overrideUserInterfaceStyle = .dark
    let root = UIViewController()
    let host = UIHostingController(rootView: view.safeAreaPadding(device.safeArea))
    host.safeAreaRegions = []
    host.view.backgroundColor = .black
    host.view.autoresizingMask = []
    root.addChild(host)
    root.view.addSubview(host.view)
    host.didMove(toParent: root)
    window.rootViewController = root
    window.isHidden = false
    host.view.frame = CGRect(origin: onScreen(in: window).origin, size: device.size)
    window.layoutIfNeeded()
    // Long enough for what animates in on appearing (the connection ring, the message card).
    try await Task.sleep(for: .milliseconds(900))
    return (window, host.view)
}

/// A picture of a view.
///
/// Glass is made from what is behind it on the simulator's own screen. So a view with glass in it
/// is moved until each piece of it in turn is on the stage, a fringe inside the stage's edge
/// wherever the view goes on past it, and only that piece is kept from each drawing. Glass that
/// has just come onto the screen is not drawn yet in the same moment, so every move is followed by
/// a wait. The clock in a still stands, so the pieces agree.
@MainActor
private func picture(of canvas: UIView, _ device: Device) async -> UIImage {
    let format = UIGraphicsImageRendererFormat()
    format.scale = device.scale
    format.opaque = true
    let bounds = CGRect(origin: .zero, size: device.size)
    func draw(_ rect: CGRect) -> UIImage {
        UIGraphicsImageRenderer(bounds: rect, format: format).image { _ in
            canvas.drawHierarchy(in: bounds, afterScreenUpdates: true)
        }
    }
    guard device.glass, let window = canvas.window else { return draw(bounds) }

    let stage = onScreen(in: window)
    /// The pieces along one side: where each starts, how long it is, and what is left before it.
    func cut(_ length: CGFloat, _ room: CGFloat) -> [(start: CGFloat, length: CGFloat, lead: CGFloat)] {
        var pieces = [(start: CGFloat, length: CGFloat, lead: CGFloat)]()
        var start: CGFloat = 0
        while start < length {
            let lead = start == 0 ? 0 : fringe
            let rest = length - start
            let piece = rest <= room - lead ? rest : room - lead - fringe
            pieces.append((start, piece, lead))
            start += piece
        }
        return pieces
    }
    var pieces = [(rect: CGRect, image: UIImage)]()
    for row in cut(bounds.height, stage.height) {
        for column in cut(bounds.width, stage.width) {
            let origin = CGPoint(x: stage.minX + column.lead - column.start, y: stage.minY + row.lead - row.start)
            if canvas.frame.origin != origin {
                canvas.frame.origin = origin
                try? await Task.sleep(for: .milliseconds(150))
            }
            let rect = CGRect(x: column.start, y: row.start, width: column.length, height: row.length)
            pieces.append((rect, draw(rect)))
        }
    }
    return UIGraphicsImageRenderer(bounds: bounds, format: format).image { _ in
        for piece in pieces { piece.image.draw(in: piece.rect) }
    }
}

@MainActor
private func strike(_ window: UIWindow) {
    window.isHidden = true
    window.rootViewController = nil
}

@MainActor
private func shoot(_ name: String, _ device: Device, _ view: some View) async throws {
    let (window, canvas) = try await mount(device, view)
    let image = await picture(of: canvas, device)
    strike(window)
    let file = folder.appendingPathComponent(name + ".png")
    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try #require(image.pngData()).write(to: file)
}

/// A picture of a whole window with `view` in it, for what the system puts up over a view.
@MainActor
private func shootWindow(_ name: String, _ view: some View) async throws {
    let scene = try await activeScene()
    let window = UIWindow(windowScene: scene)
    window.overrideUserInterfaceStyle = .dark
    window.rootViewController = UIHostingController(rootView: view)
    window.isHidden = false
    try await Task.sleep(for: .milliseconds(2000))
    let format = UIGraphicsImageRendererFormat()
    format.scale = 2
    let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
        window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
    }
    window.rootViewController?.dismiss(animated: false)
    strike(window)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try #require(image.pngData()).write(to: folder.appendingPathComponent(name + ".png"))
}

/// What the system draws over an app and a window in a test does not have: the status bar at
/// 9:41 and the home indicator.
private struct StoreChrome<Content: View>: View {
    var tablet: Bool
    @ViewBuilder var content: Content

    var body: some View {
        content
            // Each fills the whole window before it leaves the safe area, so that it is put
            // at the window's edge and not in the middle of what it was given.
            .overlay {
                statusBar
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .ignoresSafeArea()
            }
            .overlay {
                Capsule()
                    .fill(.white.opacity(0.9))
                    .frame(width: tablet ? 320 : 148, height: tablet ? 6 : 5)
                    .padding(.bottom, 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .ignoresSafeArea()
            }
            .allowsHitTesting(true)
    }

    @ViewBuilder private var statusBar: some View {
        if tablet {
            HStack(spacing: 6) {
                Text("9:41")
                Text("Tue Sep 9")
                Spacer()
                Image(systemName: "wifi")
                Text("100%")
                Image(systemName: "battery.100percent").font(.system(size: 17, weight: .regular))
            }
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 22)
            .frame(height: 24)
        } else {
            HStack(spacing: 6) {
                Text("9:41").font(.system(size: 17, weight: .semibold))
                Spacer()
                Image(systemName: "cellularbars")
                Image(systemName: "wifi")
                Image(systemName: "battery.100percent").font(.system(size: 20, weight: .regular))
            }
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.leading, 56)
            .padding(.trailing, 40)
            .frame(height: 24)
            .padding(.top, 21)
        }
    }
}

/// Films a change: the view is put up, `change` is made, and a frame is kept as often as one can
/// be drawn until `length` has passed. The frames go to `motion/<name>/`, named for the
/// milliseconds since the change, after one of how it stood before.
///
/// `slowed` is how much slower than life `Motion` goes meanwhile. The simulator in CI draws a frame
/// of the display in an eighth of a second and one with glass in it in half a second, so at full
/// speed a change would be over in two. What the system animates, what a finger does, and the
/// clock and its colours keep real time. Glass is not drawn truly in a film.
@MainActor
private func film(
    _ name: String, _ device: Device, _ view: some View,
    for length: Duration? = nil, slowed: Double = 4, _ change: @MainActor () -> Void
) async throws {
    let (window, canvas) = try await mount(device, view)
    let filmed = length ?? .milliseconds(slowed > 4 ? 5000 : 3000)
    Motion.slowdown = slowed
    defer { Motion.slowdown = 1 }
    var frames = [(name: "0000-before", image: await picture(of: canvas, device))]
    let clock = ContinuousClock()
    let start = clock.now
    change()
    while clock.now - start < filmed {
        // Gives the main thread back, so that the next frame of the animation is worked out.
        try await Task.sleep(for: .milliseconds(12))
        let passed = (clock.now - start).components
        let milliseconds = Int(passed.seconds) * 1000 + Int(passed.attoseconds / 1_000_000_000_000_000)
        frames.append((String(format: "%04d", milliseconds), await picture(of: canvas, device)))
    }
    strike(window)

    let reel = folder.appendingPathComponent("motion/" + name, isDirectory: true)
    try? FileManager.default.removeItem(at: reel)
    try FileManager.default.createDirectory(at: reel, withIntermediateDirectories: true)
    for frame in frames {
        try #require(frame.image.jpegData(compressionQuality: 0.85)).write(to: reel.appendingPathComponent(frame.name + ".jpg"))
    }
}

#endif
