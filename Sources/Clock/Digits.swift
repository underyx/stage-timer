import CoreText
import SwiftUI
import UIKit

/// The time, as large as it goes in the space it is given.
///
/// It is a shape, made of the outlines of the system font, and not a `Text`:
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

    func path(in rect: CGRect) -> Path {
        let block = Block(text, stacked: stacked)
        let limit = Block(widest, stacked: stacked)
        let width = max(block.digits + block.hang, limit.digits + limit.hang)
        let height = max(block.height, limit.height)
        guard width > 0, rect.width > 0, rect.height > 0 else { return Path() }

        let scale = min(rect.width / width, rect.height / height)
        // The digits are centred and the sign hangs out to their left, unless there is no room.
        let left = max(rect.midX - block.digits * scale / 2, rect.minX + block.hang * scale)
        let top = rect.midY - block.height * scale / 2
        let place = CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: left, ty: top)

        var path = Path()
        for piece in block.pieces {
            path.addPath(piece.glyph.outline, transform: piece.transform.concatenating(place))
        }
        return path
    }

    /// Whether a space is tall enough for the parts of the time to go under one another.
    static func stacks(in size: CGSize) -> Bool {
        size.height > size.width * 0.9
    }
}

/// A time laid out in units of the height of a digit, from the top left corner of its digits.
private struct Block {
    struct Piece {
        var glyph: Typeface.Glyph
        var transform: CGAffineTransform
    }

    var pieces = [Piece]()
    /// The width of the digits.
    var digits: CGFloat = 0
    /// How far the sign of a stacked time hangs out to the left of them.
    var hang: CGFloat = 0
    var height: CGFloat = 1

    /// Between two rows.
    private static let gap: CGFloat = 0.2
    /// The sign of a stacked time, against its digits.
    private static let signScale: CGFloat = 0.5

    init(_ text: String, stacked: Bool) {
        guard stacked else {
            for character in text {
                guard let glyph = Typeface.glyphs[character] else { continue }
                pieces.append(Piece(glyph: glyph, transform: .init(translationX: digits + glyph.width / 2, y: 0)))
                digits += glyph.width
            }
            return
        }
        // 5:00 is 05 over 00, so that the rows are the same width and stay it.
        let rows = text.drop { $0 == "+" }.split(separator: ":").map { part -> String in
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
        if text.hasPrefix("+"), let sign = Typeface.glyphs["+"] {
            hang = sign.width * Self.signScale
            // Beside the middle of the first row.
            let transform = CGAffineTransform(
                a: Self.signScale, b: 0, c: 0, d: Self.signScale,
                tx: -hang / 2, ty: (1 - Self.signScale) / 2
            )
            pieces.append(Piece(glyph: sign, transform: transform))
        }
    }
}

/// The cuts of the system font that the time could be set in.
enum Cut: String, CaseIterable {
    case standard, rounded, condensed

    /// The one in use. Only a picture changes it.
    nonisolated(unsafe) static var current = Cut.standard

    fileprivate var font: UIFont {
        switch self {
        case .standard:
            return .systemFont(ofSize: 1000, weight: .semibold)
        case .rounded:
            let plain = UIFont.systemFont(ofSize: 1000, weight: .semibold)
            return plain.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: 1000) } ?? plain
        case .condensed:
            return .systemFont(ofSize: 1000, weight: .medium, width: .condensed)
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

    static var digitWidth: CGFloat { glyphs["0"]?.width ?? 1 }
    static var glyphs: [Character: Glyph] { cuts[Cut.current] ?? [:] }

    private static let cuts = Dictionary(uniqueKeysWithValues: Cut.allCases.map { ($0, outlines($0.font)) })

    private static func outlines(_ system: UIFont) -> [Character: Glyph] {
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
    }
}
