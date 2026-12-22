import SwiftUI

/// The operator's side: the clock, as large as the device allows, and the controls over it.
///
/// **What cannot be done now is not there to be pressed.** Before a start the deck has the mode
/// and the lengths. Once a run is under way it has more and less time in their place, and Reset
/// waits until the run is paused or over (`TimerModel`), so a stray tap cannot cost anyone their
/// talk and nothing has to ask whether it was meant.
///
/// A tap on the clock gives it the whole device, for a phone on a lectern or a room without a
/// display. Another tap brings the controls back.
struct ControlView: View {
    @Environment(TimerModel.self) private var model
    @State private var fillsDevice: Bool
    @State private var sheet: ControlSheet?
    @State private var remark = Remark()
    /// Whether a tap or a key filled the device, and not `init`.
    @State private var justFilled = false

    /// Taps on the clock from outside. Only a film makes any.
    private let taps: Int

    /// `fillsDevice` starts it as after a tap on the clock, for a picture of that.
    init(fillsDevice: Bool = false, taps: Int = 0) {
        _fillsDevice = State(initialValue: fillsDevice)
        self.taps = taps
    }

    var body: some View {
        GeometryReader { geo in
            layout(for: geo.size)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background { Backdrop(audience: audience).ignoresSafeArea() }
        .background { Shortcuts(fillsDevice: $fillsDevice, remark: remark) }
        .overlay(alignment: .topLeading) { if fillsDevice, justFilled { WayBack() } }
        .foregroundStyle(Palette.text)
        .tint(Palette.amber.color)
        .preferredColorScheme(.dark)
        .statusBarHidden(fillsDevice)
        .persistentSystemOverlays(fillsDevice ? .hidden : .automatic)
        // The keys are sized for fingers. Type may grow, but not until the rows break.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .modifier(Haptics())
        .onChange(of: fillsDevice) { _, fills in
            justFilled = fills
            if fills { model.filledTheDevice() }
        }
        .onChange(of: taps) { fill() }
        .sheet(item: $sheet) { SheetContent(sheet: $0).environment(model) }
    }

    private var audience: Audience { fillsDevice ? .room : .desk }

    // MARK: Layout

    @ViewBuilder
    private func layout(for size: CGSize) -> some View {
        if size.width > size.height, size.height < 560 {
            // A phone on its side: the clock beside the controls.
            HStack(spacing: 24) {
                VStack(spacing: 8) {
                    clock
                    if !fillsDevice { Caption(remark: remark).transition(Motion.makeWay) }
                }
                if !fillsDevice {
                    VStack(spacing: 0) {
                        TopBar(fill: fill, sheet: $sheet)
                        Spacer(minLength: 8)
                        Deck(sheet: $sheet, remark: remark, across: false, rowGap: 12, transport: 64)
                    }
                    .frame(width: min(size.width * 0.5, 380))
                    .transition(controls)
                }
            }
            .padding(.horizontal, fillsDevice ? 0 : 12)
            .padding(.vertical, fillsDevice ? 0 : 10)
        } else {
            VStack(spacing: 0) {
                if !fillsDevice {
                    TopBar(fill: fill, sheet: $sheet)
                        .padding(.bottom, 16)
                        .transition(Motion.makeWay)
                }
                clock
                if !fillsDevice {
                    VStack(spacing: Spacing.rows) {
                        Caption(remark: remark)
                        Deck(
                            sheet: $sheet, remark: remark, across: size.width >= 900,
                            rowGap: Spacing.rows, transport: size.width >= 900 ? 84 : 76
                        )
                    }
                    .frame(maxWidth: size.width >= 900 ? .infinity : 680)
                    .padding(.top, 16)
                    .transition(controls)
                }
            }
            .padding(.horizontal, fillsDevice ? 0 : (size.width >= 700 ? 24 : 16))
            .padding(.top, fillsDevice ? 0 : 8)
            .padding(.bottom, fillsDevice ? 0 : 12)
        }
    }

    private var controls: AnyTransition { AnyTransition.move(edge: .bottom).combined(with: Motion.makeWay) }

    private var clock: some View {
        Readout(audience: audience)
            .contentShape(Rectangle())
            .onTapGesture(perform: fill)
            .accessibilityAction(named: fillsDevice ? "Show the controls" : "Fill the screen", fill)
    }

    private func fill() {
        withAnimation(Motion.room) { fillsDevice.toggle() }
    }
}

/// Said for a few seconds when the clock has taken the device: there is nothing else on it. It is
/// in the corner that the message and the time of day leave free, and comes once the keys are gone.
private struct WayBack: View {
    @State private var shown = false

    var body: some View {
        Text("Tap for the controls")
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.black.opacity(0.75), in: Capsule())
            .padding(12)
            .opacity(shown ? 1 : 0)
            .allowsHitTesting(false)
            .task {
                withAnimation(Motion.fade.delay(0.4 * Motion.slowdown)) { shown = true }
                try? await Task.sleep(for: .seconds(3))
                withAnimation(Motion.fade) { shown = false }
            }
            .transition(AnyTransition.opacity)
    }
}

/// A word to the operator in the caption's place, gone in a moment. For a key that did nothing,
/// so that it says why.
@MainActor @Observable
final class Remark {
    private(set) var text: String?
    /// How many there have been.
    private(set) var count = 0
    @ObservationIgnored private var end: Task<Void, Never>?

    func say(_ text: String) {
        self.text = text
        count += 1
        end?.cancel()
        end = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            self?.text = nil
        }
    }
}

extension TimerModel {
    /// What the third key of the transport does, and `r` on a keyboard.
    func pressReset(_ remark: Remark) {
        if canUndoReset {
            undoReset()
        } else if !reset(), !isPristine {
            remark.say("Pause first, then reset")
        }
    }
}

/// The keyboard, whatever is on the screen: the keys these stand for are not there while the
/// clock has the device.
private struct Shortcuts: View {
    @Environment(TimerModel.self) private var model
    @Binding var fillsDevice: Bool
    var remark: Remark

    var body: some View {
        ZStack {
            key(.space) { model.toggle() }
            key("b") { model.blackout.toggle() }
            key("m") { model.showMessage.toggle() }
            key("r") { model.pressReset(remark) }
            key("f") { withAnimation(Motion.room) { fillsDevice.toggle() } }
            key(.escape) { withAnimation(Motion.room) { fillsDevice = false } }
        }
        .opacity(0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func key(_ key: KeyEquivalent, action: @escaping () -> Void) -> some View {
        Button("", action: action).keyboardShortcut(key, modifiers: [])
    }
}

/// What is felt. The operator is looking at the stage, not at the device.
private struct Haptics: ViewModifier {
    @Environment(TimerModel.self) private var model

    func body(content: Content) -> some View {
        content
            .sensoryFeedback(trigger: model.phase) { _, phase in
                guard !model.isPristine else { return nil }
                switch phase {
                case .normal: return nil
                case .warning: return .impact(weight: .light)
                case .overtime: return .warning
                }
            }
            .sensoryFeedback(trigger: model.isRunning) { _, running in
                .impact(weight: running ? .medium : .light)
            }
            .sensoryFeedback(trigger: model.displays.isEmpty) { _, none in
                none ? .warning : .success
            }
            .sensoryFeedback(.selection, trigger: model.blackout)
            .sensoryFeedback(.selection, trigger: model.showMessage)
            .sensoryFeedback(.selection, trigger: model.mode)
            .sensoryFeedback(.selection, trigger: model.duration)
            .sensoryFeedback(.success, trigger: model.canUndoReset) { _, reset in reset }
    }
}
