import SwiftUI

/// A key: a capsule that fills the frame its row gives it.
///
/// Keys float over the clock, so they are Liquid Glass where the system has it (iOS 26) and a
/// translucent fill before that. A key that is lit, because it is the one to press or because it
/// is on, is solid paper with dark ink.
///
/// Lighting up is not animated. It is the answer to a finger, and halfway between the two the
/// words can be read on neither.
struct KeyStyle: ButtonStyle {
    var lit = false
    /// Nothing to do here now, but the key keeps its place, and may still say why.
    var dim = false

    func makeBody(configuration: Configuration) -> some View {
        Face(style: self, configuration: configuration)
    }

    // `isEnabled` reaches a view and not a style.
    private struct Face: View {
        let style: KeyStyle
        let configuration: ButtonStyleConfiguration
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(style.lit ? Palette.ink : Palette.text)
                .opacity(style.dim || !isEnabled ? 0.4 : 1)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .onGlass(lit: style.lit, pressed: configuration.isPressed)
        }
    }
}

/// A key inside a track (the lengths, the mode), which has the glass for all of them.
struct SegmentStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.5 : 1)
            .contentShape(Rectangle())
    }
}

extension View {
    /// The body of a key or of a track.
    @ViewBuilder
    func onGlass(lit: Bool = false, pressed: Bool = false) -> some View {
        if #available(iOS 26.0, *), Glass.isOn {
            background(lit ? Palette.text : .clear, in: Capsule())
                .contentShape(Capsule())
                // It answers a finger itself.
                .glassEffect(.regular.interactive(), in: Capsule())
        } else {
            background(lit ? Palette.text : Palette.key, in: Capsule())
                .contentShape(Capsule())
                .opacity(pressed ? 0.6 : 1)
                .scaleEffect(pressed ? 0.97 : 1)
                .animation(.easeOut(duration: 0.12), value: pressed)
        }
    }
}

enum Glass {
    /// Always true in the app. The tests turn it off to draw what iOS 17 and 18 show, which no
    /// simulator in CI runs. Unsafe by the compiler's lights only, as `Motion.slowdown` is.
    nonisolated(unsafe) static var isOn = true
}

enum Spacing {
    /// Between two keys. At 8 the owner found them too densely packed (2026-11-25): glass has a
    /// soft edge, and two keys that near read as one.
    static let keys: CGFloat = 12
    static let rows: CGFloat = 16
}
