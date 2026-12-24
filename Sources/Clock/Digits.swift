import CoreText
import SwiftUI
import UIKit

/// The time, as large as it goes in the space it is given.
///
/// It is a shape, made of the outlines of the rounded system font, and not a `Text`:
/// - it fills its space by the height of the digits themselves, not by a line of type around them;
/// - a new time is a new outline and nothing can animate it, while the space can still grow and
///   shrink smoothly and the digits with it, sharp at every size;
/// - every digit has the same width, so nothing shifts from one second to the next.
///
/// In a tall space the hours, minutes and seconds go under one another, which on a phone held
/// upright makes them nearly twice as large.
struct Digits: Shape {
    var text: String
    /// The widest time that will be shown here. The size is worked out for this one, so that the
    /// digits do not grow when 10:00 becomes 9:59.
    var widest: String
    var stacked: Bool
    /// How much of the plus is there, 0 to 1. It is the one part of the time that animates: past
    /// zero it grows in from nothing, and the digits make room for it as it does.
    var sign: CGFloat

    var animatableData: CGFloat {
        get { sign }
        set { sign = newValue }
    }

    /// The plus of a stacked time, against its digits.
    private static let stackedSign: CGFloat = 0.3

    func path(in rect: CGRect) -> Path {
        let block = Block(text, stacked: stacked)
        let limit = Block(widest, stacked: stacked)
        let plus = Typeface.glyphs["+"]
        // A spring goes a little past where it is heading.
        let signScale = max(sign, 0) * (stacked ? Self.stackedSign : 1)
        let hang = (plus?.width ?? 0) * signScale
        // On one line the plus is part of the time, and the two are centred together. Stacked, it
        // is beside the first row only, so the digits stay in the middle and there is as much
        // room on their other side.
        let width = max(block.digits + hang * (stacked ? 2 : 1), limit.digits)
        let height = max(block.height, limit.height)
        guard width > 0, rect.width > 0, rect.height > 0 else { return Path() }

        let scale = min(rect.width / width, rect.height / height)
        let left = rect.midX + ((stacked ? 0 : hang) - block.digits) * scale / 2
        let top = rect.midY - block.height * scale / 2
        let place = CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: left, ty: top)

        var path = Path()
        for piece in block.pieces {
            path.addPath(piece.glyph.outline, transform: piece.transform.concatenating(place))
        }
        if let plus, signScale > 0 {
            // In the middle of its room, beside the middle of the first row.
            let grown = CGAffineTransform(
                a: signScale, b: 0, c: 0, d: signScale, tx: -hang / 2, ty: (1 - signScale) / 2
            )
            path.addPath(plus.outline, transform: grown.concatenating(place))
        }
        return path
    }

    /// Whether a space is tall enough for the parts of the time to go under one another.
    static func stacks(in size: CGSize) -> Bool {
        size.height > size.width * 0.9
    }
}

/// The digits of a time and what is between them, without its sign, laid out in units of the height
/// of a digit from their top left corner.
private struct Block {
    struct Piece {
        var glyph: Typeface.Glyph
        var transform: CGAffineTransform
    }

    var pieces = [Piece]()
    /// The width of the digits.
    var digits: CGFloat = 0
    var height: CGFloat = 1

    /// Between two rows.
    private static let gap: CGFloat = 0.2

    init(_ time: String, stacked: Bool) {
        let text = time.drop { $0 == "+" }
        guard stacked else {
            for character in text {
                guard let glyph = Typeface.glyphs[character] else { continue }
                pieces.append(Piece(glyph: glyph, transform: .init(translationX: digits + glyph.width / 2, y: 0)))
                digits += glyph.width
            }
            return
        }
        // 5:00 is 05 over 00, so that the rows are the same width and stay it.
        let rows = text.split(separator: ":").map { part -> String in
            part.count < 2 ? "0" + String(part) : String(part)
        }
        let cell = Typeface.digitWidth
        digits = CGFloat(rows.map(\.count).max() ?? 0) * cell
        height = CGFloat(rows.count) + CGFloat(max(rows.count - 1, 0)) * Self.gap
        for (row, part) in rows.enumerated() {
            var x = digits - CGFloat(part.count) * cell
            for character in part {
                guard let glyph = Typeface.glyphs[character] else { continue }
                pieces.append(Piece(
                    glyph: glyph,
                    transform: .init(translationX: x + cell / 2, y: CGFloat(row) * (1 + Self.gap))
                ))
                x += cell
            }
        }
    }
}

private enum Typeface {
    struct Glyph: Sendable {
        /// In units of the height of a digit: its middle at x = 0, the top of a digit at y = 0
        /// and the line it stands on at y = 1.
        var outline: Path
        var width: CGFloat
    }

    static let digitWidth = glyphs["0"]?.width ?? 1

    static let glyphs: [Character: Glyph] = {
        let plain = UIFont.systemFont(ofSize: 1000, weight: .semibold)
        let system = plain.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: 1000) } ?? plain
        let font = system as CTFont
        let unit = 1 / system.capHeight

        func glyph(_ character: Character) -> Glyph? {
            var characters = Array(String(character).utf16)
            var glyphs = [CGGlyph](repeating: 0, count: characters.count)
            guard CTFontGetGlyphsForCharacters(font, &characters, &glyphs, characters.count),
                  let outline = CTFontCreatePathForGlyph(font, glyphs[0], nil)
            else { return nil }
            let advance = CTFontGetAdvancesForGlyphs(font, .horizontal, glyphs, nil, 1)
            let bounds = outline.boundingBoxOfPath
            // A colon and a sign sit on the middle of the digits, not where small letters are.
            let sink = character.isNumber ? 0 : bounds.midY * unit - 0.5
            let upright = CGAffineTransform(
                a: unit, b: 0, c: 0, d: -unit, tx: -bounds.midX * unit, ty: 1 + sink
            )
            return Glyph(outline: Path(outline).applying(upright), width: CGFloat(advance) * unit)
        }

        var all = [Character: Glyph]()
        for character in "0123456789:+" {
            all[character] = glyph(character)
        }
        let widest = "0123456789".compactMap { all[$0]?.width }.max() ?? 1
        for digit in "0123456789" {
            all[digit]?.width = widest
        }
        return all
    }()
}
