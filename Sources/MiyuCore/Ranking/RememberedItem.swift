import Foundation

/// A result that does not live in the in-memory catalog (a file, folder, link or web search),
/// saved when it is opened so it can be offered again instantly, without asking Spotlight.
public struct RememberedItem: Codable, Equatable {
    public enum Kind: String, Codable { case file, folder, url, web }

    public let id: String
    public let title: String
    public let subtitle: String
    public let kind: Kind
    /// Path for files and folders, URL for links and web searches.
    public let target: String
    /// What was searched (web searches), so it can be found by that text too.
    public let query: String?

    public init(id: String, title: String, subtitle: String, kind: Kind, target: String, query: String? = nil) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.kind = kind
        self.target = target
        self.query = query
    }
}
