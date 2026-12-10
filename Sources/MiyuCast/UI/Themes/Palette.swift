import AppKit

/// Colors of a theme. Renderers that draw their own chrome (Aqua, Platinum) use only some.
struct Palette {
    /// Window fill over the blur (translucent) and without blur (snapshots, preview window).
    var background: NSColor
    var solidBackground: NSColor
    var text: NSColor
    var secondaryText: NSColor
    /// Selection fill, caret and matched letters.
    var accent: NSColor
    var selectedText: NSColor
    var selectedSecondaryText: NSColor
    var match: NSColor
    var separator: NSColor
    var placeholder: NSColor
    var border: NSColor
    var keycapFill: NSColor
}
