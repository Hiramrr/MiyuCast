import Foundation
import MiyuCore

/// The scanned apps on disk, for an instant cold start when installed apps have not changed
/// (`AppScanner.signature()` tells).
enum AppCatalogCache {
    private struct CachedCatalog: Codable {
        struct Entry: Codable {
            let path: String
            let title: String
            let subtitle: String
            let aliases: [String]
        }
        let signature: String
        let savedAt: TimeInterval
        let entries: [Entry]
    }

    private static var cacheURL: URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("com.miyu.MiyuCast/apps.v1.json")
    }

    /// Loads cached apps if the cache exists and its directory/language signature still matches.
    static func load(matching sig: String) -> (items: [Item], savedAt: Date)? {
        guard let url = cacheURL,
              let data = try? Data(contentsOf: url),
              let cached = try? JSONDecoder().decode(CachedCatalog.self, from: data),
              cached.signature == sig else { return nil }
        let items = cached.entries.map { e in
            Item(id: e.path, title: e.title, subtitle: e.subtitle, kind: .app, aliases: e.aliases,
                 icon: .file(e.path), action: .openApp(URL(fileURLWithPath: e.path)), path: e.path)
        }
        return (items, Date(timeIntervalSince1970: cached.savedAt))
    }

    static func save(_ items: [Item], signature sig: String) {
        guard let url = cacheURL else { return }
        let entries = items.compactMap { item -> CachedCatalog.Entry? in
            guard let path = item.path else { return nil }
            return CachedCatalog.Entry(path: path, title: item.title, subtitle: item.subtitle,
                                       aliases: Array(item.searchTexts.dropFirst()))
        }
        let dir = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let payload = CachedCatalog(signature: sig, savedAt: Date().timeIntervalSince1970, entries: entries)
        if let data = try? JSONEncoder().encode(payload) {
            try? data.write(to: url, options: .atomic)
        }
    }
}
