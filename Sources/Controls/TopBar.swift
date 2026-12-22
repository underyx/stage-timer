import SwiftUI

/// Over the clock: which kind of timer it is, and the ways out of this screen.
struct TopBar: View {
    @Environment(TimerModel.self) private var model
    var fill: () -> Void
    @Binding var sheet: ControlSheet?

    var body: some View {
        HStack(spacing: Spacing.keys) {
            ZStack(alignment: .leading) {
                // Another mode is another timer, so it cannot be had while there is a run.
                if model.isPristine {
                    ModeSwitch().transition(Motion.swap)
                } else {
                    RunTitle().transition(Motion.swap)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: fill) {
                Image(systemName: "arrow.up.left.and.arrow.down.right").font(.body.weight(.semibold))
            }
            .buttonStyle(KeyStyle())
            .frame(width: 44)
            .accessibilityLabel("Fill the screen")

            Button { sheet = .settings } label: {
                Image(systemName: "gearshape").font(.body.weight(.semibold))
            }
            .buttonStyle(KeyStyle())
            .frame(width: 44)
            .accessibilityLabel("Settings")
        }
        .frame(height: 44)
        .modifier(ClearOfWindowControls())
    }
}

/// Countdown or stopwatch. The first thing decided about a talk, so it is on the main screen,
/// where the owner looked for it.
private struct ModeSwitch: View {
    @Environment(TimerModel.self) private var model

    var body: some View {
        let modes = TimerModel.Mode.allCases
        HStack(spacing: 0) {
            ForEach(modes) { mode in
                Button { model.mode = mode } label: {
                    // Both words are the same colour all the time. Lit by the choice, they
                    // changed at the tap while the light under them was still on its way.
                    Text(mode.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .buttonStyle(SegmentStyle())
                .accessibilityAddTraits(model.mode == mode ? .isSelected : [])
            }
        }
        .background {
            GeometryReader { geo in
                let half = geo.size.width / CGFloat(modes.count)
                Capsule()
                    .fill(Palette.text.opacity(0.22))
                    .padding(4)
                    .frame(width: half)
                    .offset(x: half * CGFloat(modes.firstIndex(of: model.mode) ?? 0))
            }
            .animation(Motion.glide, value: model.mode)
        }
        .onGlass()
        .frame(maxWidth: 260)
    }
}

/// What this run was set to, while there is one.
private struct RunTitle: View {
    @Environment(TimerModel.self) private var model

    var body: some View {
        HStack(spacing: 6) {
            switch model.mode {
            case .stopwatch:
                Text("Stopwatch")
            case .countdown:
                Text(TimerState.format(model.duration)).monospacedDigit()
                if model.extraTime != 0 {
                    Text((model.extraTime < 0 ? "−" : "+") + TimerState.format(abs(model.extraTime).rounded()))
                        .monospacedDigit()
                        .foregroundStyle(Palette.secondary)
                } else {
                    Text("countdown").foregroundStyle(Palette.secondary)
                }
            }
        }
        .font(.headline)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .padding(.leading, 4)
        .accessibilityElement(children: .combine)
    }
}

/// On iPadOS 26 a window has its own controls in its top left corner, over the app.
private struct ClearOfWindowControls: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.containerCornerOffset(.leading, sizeToFit: true)
        } else {
            content
        }
    }
}

// MARK: - Under the clock

/// Who can see the clock, and when it will be done.
struct Caption: View {
    @Environment(TimerModel.self) private var model
    var remark: Remark

    var body: some View {
        // Once a second is all that an end time needs.
        TimelineView(.periodic(from: model.tickingSince, by: 1)) { tick in
            Line(remark: remark, tick: tick.date)
        }
        .frame(height: 22)
    }

    private struct Line: View {
        @Environment(TimerModel.self) private var model
        var remark: Remark
        /// Only a reason to draw again, as in `Field`.
        let tick: Date

        var body: some View {
            ZStack {
                if let text = remark.text {
                    Text(text)
                        .fontWeight(.semibold)
                        .transition(Motion.swap)
                } else {
                    HStack(spacing: 8) {
                        Circle()
                            .strokeBorder(Palette.text, lineWidth: model.displays.isEmpty ? 1.5 : 4)
                            .frame(width: 8, height: 8)
                            .accessibilityHidden(true)
                        Text(DisplayWords.short(model.displays))
                            .layoutPriority(1)
                        Spacer(minLength: 12)
                        Text(timing)
                            .fontWeight(model.blackout ? .semibold : .regular)
                            .monospacedDigit()
                    }
                    .transition(Motion.swap)
                }
            }
            .font(.subheadline)
            .foregroundStyle(remark.text == nil && !model.blackout ? Palette.secondary : Palette.text)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .frame(maxWidth: .infinity)
        }

        private var timing: String {
            if model.blackout { return "Blacked out" }
            if model.isFinished { return "Finished" }
            if !model.isRunning, !model.isPristine { return "Paused" }
            switch model.mode {
            case .stopwatch:
                return model.isPristine ? "Counts up" : "Since " + time(model.now - model.elapsed)
            case .countdown:
                if model.isPristine {
                    return model.amberAt > 0 ? "Amber at " + TimerState.format(model.amberAt) : ""
                }
                let end = time(model.now + (model.target - model.elapsed))
                return model.phase == .overtime ? "Over since " + end : "Ends " + end
            }
        }

        private func time(_ date: Date) -> String {
            date.formatted(date: .omitted, time: .shortened)
        }
    }
}

/// The words for what is connected.
enum DisplayWords {
    static func short(_ displays: [String: DisplayKind]) -> String {
        switch DisplayKind.audience(of: displays) {
        case DisplayKind.external.rawValue: "External screen"
        case DisplayKind.window.rawValue: "Display window"
        default: "This device only"
        }
    }

    static func hint(_ displays: [String: DisplayKind], windows: Bool) -> String {
        let kinds = Set(displays.values)
        if kinds.contains(.window) {
            return "Drag the display window to the other screen and make it full screen."
        }
        if kinds.contains(.external) {
            return "The other screen shows the clock and nothing else."
        }
        let mirrored = "Connect a display by cable, or with AirPlay Screen Mirroring, and it shows the clock and nothing else."
        return windows ? mirrored + " If yours extends the desktop instead, open a display window and drag it there." : mirrored
    }
}
