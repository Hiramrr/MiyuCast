import AppKit

/// The flat modern style, used by the light, dark and Nord themes.
final class ModernRenderer: ThemeRenderer {
    let blur: NSVisualEffectView.Material?

    init(id: ThemeID, palette: Palette, isDark: Bool, blur: NSVisualEffectView.Material?) {
        self.blur = blur
        super.init(id: id, palette: palette, isDark: isDark)
    }

    override var blurMaterial: NSVisualEffectView.Material? { blur }
    override var fieldEditNudge: CGFloat { 1 }
    override var placeholderNudge: CGFloat { 1 }
}
