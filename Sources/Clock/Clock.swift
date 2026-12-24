import SwiftUI

/// Who is looking at the clock.
enum Audience {
    /// The room, or a speaker: a display, or the operator's own device given over to the clock.
    case room
    /// The operator, who also has to see what the room does not: the time while it is blacked
    /// out, and that a paused clock is not going.
    case desk
}

/// The clock as a room sees it: the whole of a connected display.
struct RoomView: View {
    var body: some View {
        ZStack {
            Backdrop(audience: .room).ignoresSafeArea()
            Readout(audience: .room)
        }
        .background(Color.black.ignoresSafeArea())
    }
}

// MARK: - Colour

/// The colours of a moment.
///
/// They are worked out from the time and are never animated. White becomes amber over the first
/// moments after the mark because that much time has passed since the mark, on every screen in the
/// same frame. As animations started on a tick these fades were once a cut, and once went through
/// green.
struct Look {
    /// What the digits are filled with.
    var digits: Tone
    /// What covers everything past zero, and how much of it there is, 0 to 1.
    var flood: Tone
    var flooded: Double

    /// How long one colour takes to become the next.
    private static let turn = 0.6
    /// How long the flood pulses for, once a second.
    private static let alarm = 6.0

    @MainActor
    init(_ model: TimerModel, _ reading: TimerModel.Reading, still: Bool) {
        var amber = 0.0
        var red = 0.0
        var pulse = 0.0
        if let remaining = reading.remaining {
            if model.amberAt > 0 {
                amber = Self.eased((model.amberAt - remaining) / Self.turn)
            }
            // A countdown that stops at zero has no moments after it to fade in.
            red = model.isFinished ? 1 : Self.eased(-remaining / Self.turn)
            if remaining < 0, -remaining < Self.alarm, !still {
                pulse = (1 - cos(-remaining * 2 * .pi)) / 2
            }
        }
        digits = Palette.paper.mixed(with: Palette.amber, amber).mixed(with: Palette.white, red)
        flood = Palette.redField.mixed(with: Palette.redPulse, pulse)
        flooded = red
    }

    private static func eased(_ amount: Double) -> Double {
        let t = min(max(amount, 0), 1)
        return t * t * (3 - 2 * t)
    }
}

// MARK: - What the clock stands on

/// Black, until a countdown is over: past zero the whole screen is red.
struct Backdrop: View {
    @Environment(TimerModel.self) private var model
    var audience: Audience

    var body: some View {
        TimelineView(.periodic(from: model.tickingSince, by: model.tickInterval)) { tick in
            Contents(audience: audience, tick: tick.date)
        }
        .accessibilityHidden(true)
    }

    private struct Contents: View {
        @Environment(TimerModel.self) private var model
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        var audience: Audience
        /// Only a reason to draw again: the time is read from the model (`TimerModel.reading`).
        let tick: Date

        var body: some View {
            let look = Look(model, model.reading, still: reduceMotion)
            ZStack {
                Palette.black.color
                look.flood.color.opacity(look.flooded)
                Color.black.opacity(model.blackout ? (audience == .room ? 1 : 0.8) : 0)
            }
            .animation(Motion.fade, value: model.blackout)
        }
    }
}

// MARK: - The time, and what is said under it

/// The digits, with the message and the time of day when those are on.
struct Readout: View {
    @Environment(TimerModel.self) private var model
    var audience: Audience

    var body: some View {
        TimelineView(.periodic(from: model.tickingSince, by: model.tickInterval)) { tick in
            Contents(audience: audience, tick: tick.date)
        }
    }

    private struct Contents: View {
        @Environment(TimerModel.self) private var model
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        var audience: Audience
        /// Only a reason to draw again, as in `Backdrop`.
        let tick: Date

        var body: some View {
            let reading = model.reading
            let look = Look(model, reading, still: reduceMotion)
            GeometryReader { geo in
                let stacked = Digits.stacks(in: geo.size)
                let short = min(geo.size.width, geo.size.height)
                let margin = audience == .room ? short * 0.05 : 0
                let showsClock = model.showClock && audience == .room
                let signed = reading.text.hasPrefix("+")
                VStack(spacing: 0) {
                    Digits(text: reading.text, widest: widest(reading), stacked: stacked, sign: signed ? 1 : 0)
                        .fill(look.digits.color)
                        .animation(reduceMotion ? nil : Motion.room, value: signed)
                        .opacity(digitOpacity)
                        .padding(.top, showsClock ? short * 0.09 : 0)
                        .frame(maxHeight: stacked ? .infinity : geo.size.height * (audience == .room ? 0.72 : 0.88))
                        .frame(maxHeight: .infinity)
                        .accessibilityElement()
                        .accessibilityLabel(reading.text)
                        .accessibilityAddTraits(.updatesFrequently)
                    if model.showMessage {
                        MessageCard(text: model.message, size: CGSize(
                            width: max(geo.size.width - 2 * margin, 0),
                            height: stacked
                                ? min(geo.size.height * 0.2, geo.size.width * 0.26)
                                : min(geo.size.height * 0.28, geo.size.width * 0.16)
                        ))
                            .opacity(hidden ? 0 : 1)
                            .padding(.top, short * 0.05)
                            // Over the controls it would come up through the caption, so there it only fades.
                            .transition(reduceMotion || audience == .desk ? AnyTransition.opacity : AnyTransition.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .padding(margin)
                .overlay(alignment: .topTrailing) {
                    if showsClock {
                        Text(model.now, format: .dateTime.hour().minute())
                            .font(.system(size: short * 0.075, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(look.digits.color.opacity(0.75))
                            .opacity(hidden ? 0 : 1)
                            .padding(margin)
                            .transition(AnyTransition.opacity)
                    }
                }
            }
            .animation(Motion.room, value: model.showMessage)
            .animation(Motion.fade, value: model.showClock)
            .animation(Motion.fade, value: model.blackout)
        }

        private var hidden: Bool { model.blackout && audience == .room }

        private var digitOpacity: Double {
            switch audience {
            case .room: model.blackout ? 0 : 1
            case .desk: model.blackout || !(model.isRunning || model.isPristine || model.isFinished) ? 0.45 : 1
            }
        }

        private func widest(_ reading: TimerModel.Reading) -> String {
            model.mode == .countdown ? TimerState.format(model.target) : reading.text
        }
    }
}

/// A line for the speaker: dark on paper, so that it is not taken for part of the clock.
///
/// It is the card's size that animates, and the words are set anew for every size on the way. A
/// font size does not animate: left to themselves the words are at their last size at once, and
/// then slide to their place in a bar that is still growing.
private struct MessageCard: View, Animatable {
    var text: String
    var size: CGSize

    nonisolated var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(size.width, size.height) }
        set { size = CGSize(width: newValue.first, height: newValue.second) }
    }

    var body: some View {
        // A spring can go a little past where it is heading, and that may be zero.
        let width = max(size.width, 0), height = max(size.height, 0)
        Text(text)
            .font(.system(size: max(height * 0.52, 1), weight: .bold))
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.3)
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, height * 0.2)
            .padding(.vertical, height * 0.08)
            .frame(width: width, height: height)
            .background(Palette.text, in: RoundedRectangle(cornerRadius: height * 0.22, style: .continuous))
            // The bar and the words are moved together, and not each from where it was.
            .geometryGroup()
    }
}
