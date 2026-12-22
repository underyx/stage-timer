/// A screen, other than the operator's, that the clock is on.
enum DisplayKind: String, Sendable {
    /// A whole display that iOS hands over in place of the mirror image.
    case external
    /// A window of the app, which the operator drags to an extended display.
    case window

    /// The word analytics has for who can see the clock. A whole display counts before a window.
    static func audience(of displays: [String: DisplayKind]) -> String {
        if displays.values.contains(.external) { return external.rawValue }
        if displays.values.contains(.window) { return window.rawValue }
        return "none"
    }
}
