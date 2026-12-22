import SwiftUI

/// A colour as three numbers in sRGB, so that a mix of two is arithmetic and not an animation.
struct Tone: Equatable, Sendable {
    var red, green, blue: Double

    init(_ red: Double, _ green: Double, _ blue: Double) {
        (self.red, self.green, self.blue) = (red, green, blue)
    }

    func mixed(with other: Tone, _ amount: Double) -> Tone {
        let t = min(max(amount, 0), 1)
        return Tone(red + (other.red - red) * t, green + (other.green - green) * t, blue + (other.blue - blue) * t)
    }

    var color: Color { Color(red: red, green: green, blue: blue) }
}

/// The colours. There are four, and two of them mean something: **colour belongs to the clock.**
/// Amber is the last stretch and red is over, so nothing else is ever either. A key that is on, or
/// that is the one to press, is paper.
///
/// Always dark, whatever the system is set to: a device in a dimmed room must not be a lamp.
enum Palette {
    static let black = Tone(0.02, 0.019, 0.017)
    static let paper = Tone(0.965, 0.945, 0.91)
    static let amber = Tone(1, 0.76, 0.1)
    static let white = Tone(1, 1, 1)

    /// What the clock stands on, for as much of the time as is left. Dark enough for the digits
    /// to be read across its edge, and no more than a projector can show against black.
    static let field = Tone(0.15, 0.142, 0.13)
    static let amberField = Tone(0.33, 0.2, 0.02)
    static let redField = Tone(0.63, 0.075, 0.06)
    static let redPulse = Tone(0.9, 0.15, 0.11)

    static let text = paper.color
    static let secondary = paper.color.opacity(0.68)
    /// What is written on paper.
    static let ink = Color(red: 0.078, green: 0.067, blue: 0.051)
    /// What a sheet stands on. Not glass: the digits behind it are as large as the sheet.
    static let sheet = Color(red: 0.11, green: 0.105, blue: 0.098)
    /// A key where the system has no glass.
    static let key = Color.white.opacity(0.13)
}

/// The few things that move. A key answers at once and does not animate what it says; the digits
/// never move except to make room; the colours follow the time (`Look`).
enum Motion {
    /// How many times slower than life. Always 1 in the app; the tests that film a change raise
    /// it, because a simulator draws a frame in an eighth of a second. Unsafe by the compiler's
    /// lights only: nothing but a test writes it, from the main thread.
    nonisolated(unsafe) static var slowdown: Double = 1

    /// The clock taking the whole device, or making room.
    static var room: Animation { paced(.spring(duration: 0.5, bounce: 0.08)) }
    /// A choice moving from one side of a switch to the other.
    static var glide: Animation { paced(.spring(duration: 0.3, bounce: 0.15)) }
    static var fade: Animation { paced(.easeInOut(duration: 0.3)) }

    /// One thing in the place of another: the old one is gone at once and the new one fades in.
    /// Faded through each other, neither can be read on the way.
    static var swap: AnyTransition {
        .asymmetric(insertion: .opacity.animation(paced(.easeOut(duration: 0.2))), removal: .identity)
    }

    /// Something that is in the way of the clock when it takes the device: gone before the digits
    /// have grown to where it was.
    static var makeWay: AnyTransition {
        .asymmetric(insertion: .opacity, removal: .opacity.animation(paced(.easeOut(duration: 0.12))))
    }

    static func paced(_ animation: Animation) -> Animation {
        slowdown == 1 ? animation : animation.speed(1 / slowdown)
    }
}
