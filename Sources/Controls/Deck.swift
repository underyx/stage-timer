import SwiftUI

/// The keys: what the room is told, what the clock is set to, and the transport under the thumb.
struct Deck: View {
    @Binding var sheet: ControlSheet?
    var remark: Remark
    /// Wide enough for the message and the time to share a row.
    var across: Bool
    var rowGap: CGFloat
    /// The height of the transport.
    var transport: CGFloat

    var body: some View {
        VStack(spacing: rowGap) {
            if across {
                HStack(spacing: 32) {
                    MessageRow(sheet: $sheet).frame(maxWidth: 440)
                    TimeRow(sheet: $sheet)
                }
                .frame(height: 48)
            } else {
                MessageRow(sheet: $sheet).frame(height: 48)
                TimeRow(sheet: $sheet).frame(height: 48)
            }
            Transport(remark: remark, side: across ? 160 : 92)
                .frame(height: transport)
        }
    }
}

// MARK: - The message

/// The line for the speaker, and the key that shows it. Writing one and showing it are two things.
private struct MessageRow: View {
    @Environment(TimerModel.self) private var model
    @Binding var sheet: ControlSheet?

    var body: some View {
        HStack(spacing: Spacing.keys) {
            Button { sheet = .message } label: {
                HStack(spacing: 10) {
                    Image(systemName: "text.bubble").font(.subheadline.weight(.semibold))
                    Text(model.message.isEmpty ? "Message to the speaker" : model.message)
                        .font(.subheadline.weight(.semibold))
                        .truncationMode(.tail)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 8)
                .opacity(model.message.isEmpty ? 0.68 : 1)
            }
            .buttonStyle(KeyStyle())
            .accessibilityLabel("Message")
            .accessibilityValue(model.message)

            Button { model.showMessage.toggle() } label: {
                Text(model.showMessage ? "Hide" : "Show").font(.subheadline.weight(.semibold))
            }
            .buttonStyle(KeyStyle(lit: model.showMessage))
            .frame(width: 92)
            .disabled(model.message.isEmpty)
            .accessibilityLabel(model.showMessage ? "Hide the message" : "Show the message")
        }
    }
}

// MARK: - The time

/// Before a start, how long. After it, more or less.
private struct TimeRow: View {
    @Environment(TimerModel.self) private var model
    @Binding var sheet: ControlSheet?

    var body: some View {
        ZStack {
            if !model.isPristine {
                NudgeRow(sheet: $sheet).transition(Motion.swap)
            } else if model.mode == .countdown {
                LengthRow(sheet: $sheet).transition(Motion.swap)
            } else {
                Button { sheet = .time } label: {
                    Label("Already under way? Set the time", systemImage: "clock.arrow.circlepath")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(KeyStyle())
                .transition(Motion.swap)
            }
        }
    }
}

private struct LengthRow: View {
    @Environment(TimerModel.self) private var model
    @Binding var sheet: ControlSheet?

    private static let minutes = [1, 2, 3, 5, 10, 15, 20, 30, 45, 60]
    /// The air at either end of a strip that scrolls, in which its lengths fade out.
    private static let fade: CGFloat = 14

    var body: some View {
        HStack(spacing: Spacing.keys) {
            // All of them where they fit, and otherwise a strip to swipe.
            ViewThatFits(in: .horizontal) {
                track(sharing: true)
                    .padding(.horizontal, 4)
                    .onGlass()
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        track(sharing: false)
                    }
                    .contentMargins(.horizontal, Self.fade, for: .scrollContent)
                    .mask { faded }
                    .onAppear { proxy.scrollTo(model.duration, anchor: .center) }
                }
                .clipShape(Capsule())
                .onGlass()
            }
            Button { sheet = .time } label: {
                Image(systemName: "pencil").font(.body.weight(.semibold))
            }
            .buttonStyle(KeyStyle())
            .frame(width: 48)
            .accessibilityLabel("Another length")
        }
    }

    private func track(sharing: Bool) -> some View {
        HStack(spacing: 0) {
            ForEach(Self.minutes, id: \.self) { minutes in
                let length = TimeInterval(minutes * 60)
                let chosen = model.duration == length
                Button { model.duration = length } label: {
                    Text("\(minutes)m")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .foregroundStyle(chosen ? Palette.ink : Palette.text)
                        .frame(minWidth: 52, maxWidth: sharing ? .infinity : nil, maxHeight: .infinity)
                        // Each has its own light, and it is on or off. One light that travelled
                        // from length to length was in the way of reading them.
                        .background {
                            if chosen { Capsule().fill(Palette.text).padding(.vertical, 5) }
                        }
                }
                .buttonStyle(SegmentStyle())
                .id(length)
                .accessibilityLabel(minutes == 1 ? "1 minute" : "\(minutes) minutes")
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
    }

    private var faded: some View {
        HStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                .frame(width: Self.fade)
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: Self.fade)
        }
    }
}

/// More or less time, without stopping. Holding a key repeats it.
private struct NudgeRow: View {
    @Environment(TimerModel.self) private var model
    @Binding var sheet: ControlSheet?
    @State private var nudges = 0

    var body: some View {
        HStack(spacing: 10) {
            key("−1 min", "Take off 1 minute", -60)
            key("−10 s", "Take off 10 seconds", -10)
            Button { sheet = .time } label: {
                Image(systemName: "pencil").font(.body.weight(.semibold))
            }
            .buttonStyle(KeyStyle())
            .frame(width: 48)
            .accessibilityLabel(model.mode == .countdown ? "Set the time left" : "Set the time")
            key("+10 s", "Add 10 seconds", 10)
            key("+1 min", "Add 1 minute", 60)
        }
        .sensoryFeedback(.selection, trigger: nudges)
    }

    private func key(_ title: String, _ spoken: String, _ seconds: TimeInterval) -> some View {
        Button {
            model.nudge(by: seconds)
            nudges += 1
        } label: {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
        }
        .buttonStyle(KeyStyle())
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(spoken)
    }
}

// MARK: - The transport

/// Black out, Start and Reset. The keys on either side are the same width, and no key changes its
/// size when it changes what it says. Black out is only there with a screen to black out, and
/// Start has its room until then.
private struct Transport: View {
    @Environment(TimerModel.self) private var model
    var remark: Remark
    /// The width of the keys beside Start.
    var side: CGFloat

    var body: some View {
        HStack(spacing: Spacing.keys) {
            if model.canBlackOut {
                Button { model.blackout.toggle() } label: {
                    label("Black out", model.blackout ? "eye.slash.fill" : "eye.slash")
                }
                .buttonStyle(KeyStyle(lit: model.blackout))
                .frame(width: side)
                .accessibilityAddTraits(model.blackout ? .isSelected : [])
            }

            Button { model.toggle() } label: {
                Label(title, systemImage: model.isRunning ? "pause.fill" : "play.fill")
                    .font(.title2.weight(.bold))
            }
            .buttonStyle(KeyStyle(lit: !model.isRunning))

            Button { model.pressReset(remark) } label: {
                if model.canUndoReset {
                    label("Undo", "arrow.uturn.backward")
                } else {
                    label("Reset", "arrow.counterclockwise")
                }
            }
            .buttonStyle(KeyStyle(dim: !model.canReset && !model.canUndoReset))
            .frame(width: side)
            .accessibilityLabel(model.canUndoReset ? "Undo the reset" : "Reset")
            .accessibilityHint(model.isRunning && !model.canReset ? "Pause first" : "")
        }
    }

    private var title: String {
        if model.isRunning { return "Pause" }
        if model.isPristine { return "Start" }
        return model.isFinished ? "Restart" : "Resume"
    }

    private func label(_ title: String, _ image: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: image)
                .font(.body.weight(.semibold))
                .frame(height: 20)
            Text(title).font(.footnote.weight(.semibold))
        }
    }
}
