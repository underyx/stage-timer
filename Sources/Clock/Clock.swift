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
            Field(audience: .room).ignoresSafeArea()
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
    /// What the time left stands on.
    var field: Tone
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
        field = Palette.field.mixed(with: Palette.amberField, amber)
        flood = Palette.redField.mixed(with: Palette.redPulse, pulse)
        flooded = red
    }

    private static func eased(_ amount: Double) -> Double {
        let t = min(max(amount, 0), 1)
        return t * t * (3 - 2 * t)
    }
}

// MARK: - The time left, as an area

/// What the clock stands on: a field that covers the screen when a countdown starts and drains as
/// it runs. How much time is left can be seen without reading, from the far end of a room.
///
/// It drains along the longer side: to the left on a wide screen, down on a tall one. Past zero
/// the whole screen is red.
struct Field: View {
    @Environment(TimerModel.self) private var model
    var audience: Audience

    var body: some View {
        TimelineView(.periodic(from: model.tickingSince, by: model.tickInterval)) { tick in
            Level(audience: audience, tick: tick.date)
        }
        .accessibilityHidden(true)
    }

    private struct Level: View {
        @Environment(TimerModel.self) private var model
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        var audience: Audience
        /// Only a reason to draw again: the time is read from the model (`TimerModel.reading`).
        let tick: Date

        var body: some View {
            let reading = model.reading
            let look = Look(model, reading, still: reduceMotion)
            ZStack {
                Palette.black.color
                if let left = reading.fractionLeft {
                    Filled(fraction: left).fill(look.field.color)
                    if left > 0, left < 1 {
                        // Fainter where it passes behind words, which it would otherwise strike through.
                        Edge(fraction: left).fill(look.digits.color.opacity(audience == .room ? 0.5 : 0.25))
                    }
                }
                look.flood.color.opacity(look.flooded)
                Color.black.opacity(model.blackout ? (audience == .room ? 1 : 0.8) : 0)
            }
            .animation(Motion.fade, value: model.blackout)
        }
    }

    private struct Filled: Shape {
        var fraction: Double

        func path(in rect: CGRect) -> Path {
            Path(rect.width > rect.height
                ? CGRect(x: rect.minX, y: rect.minY, width: rect.width * fraction, height: rect.height)
                : CGRect(x: rect.minX, y: rect.maxY - rect.height * fraction, width: rect.width, height: rect.height * fraction))
        }
    }

    /// The line the time has got to. It is what moves, and the field alone is too dark to see it.
    private struct Edge: Shape {
        var fraction: Double

        func path(in rect: CGRect) -> Path {
            let line = max(min(rect.width, rect.height) * 0.003, 1.5)
            return Path(rect.width > rect.height
                ? CGRect(x: rect.minX + rect.width * fraction - line, y: rect.minY, width: line, height: rect.height)
                : CGRect(x: rect.minX, y: rect.maxY - rect.height * fraction, width: rect.width, height: line))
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
        /// Only a reason to draw again, as in `Field`.
        let tick: Date

        var body: some View {
            let reading = model.reading
            let look = Look(model, reading, still: reduceMotion)
            GeometryReader { geo in
                let stacked = Digits.stacks(in: geo.size)
                let short = min(geo.size.width, geo.size.height)
                let margin = audience == .room ? short * 0.05 : 0
                let showsClock = model.showClock && audience == .room
                VStack(spacing: 0) {
                    Digits(text: reading.text, widest: widest(reading), stacked: stacked)
                        .fill(look.digits.color)
                        .opacity(digitOpacity)
                        .padding(.top, showsClock ? short * 0.09 : 0)
                        .frame(maxHeight: stacked ? .infinity : geo.size.height * (audience == .room ? 0.72 : 0.88))
                        .frame(maxHeight: .infinity)
                        .accessibilityElement()
                        .accessibilityLabel(reading.text)
                        .accessibilityAddTraits(.updatesFrequently)
                    if model.showMessage {
                        MessageCard(text: model.message, height: stacked
                            ? min(geo.size.height * 0.2, geo.size.width * 0.26)
                            : min(geo.size.height * 0.28, geo.size.width * 0.16))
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
private struct MessageCard: View {
    var text: String
    var height: CGFloat

    var body: some View {
        Text(text)
            .font(.system(size: max(height * 0.52, 1), weight: .bold))
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.3)
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, height * 0.2)
            .padding(.vertical, height * 0.08)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(Palette.text, in: RoundedRectangle(cornerRadius: height * 0.22, style: .continuous))
    }
}
