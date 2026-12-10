import Foundation

/// One search result: an app, command, settings pane, file, calculation…
public final class Item {
    public let id: String
    public let title: String
    public let subtitle: String
    public let kind: ItemKind
    /// What the item can be found by: the title first, then aliases (no case-insensitive repeats).
    public let searchTexts: [String]
    public let icon: IconSpec
    public let action: Action
    public let path: String?
    /// Optional label drawn in the right-hand badge instead of `kind.label` (e.g. live agent status).
    public let badgeOverride: String?

    public init(id: String, title: String, subtitle: String, kind: ItemKind, aliases: [String] = [],
                icon: IconSpec, action: Action, path: String? = nil, badgeOverride: String? = nil) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.kind = kind
        var texts = [title]
        var seen: Set<String> = [title.lowercased()]
        for a in aliases where seen.insert(a.lowercased()).inserted { texts.append(a) }
        self.searchTexts = texts
        self.icon = icon
        self.action = action
        self.path = path
        self.badgeOverride = badgeOverride
    }
}
