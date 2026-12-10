import Foundation
import MiyuCore

/// Converts results the user opened (files, folders, links, web searches) to and from what
/// Frecency stores, so they come back instantly from memory instead of waiting for Spotlight.
enum RememberedItems {
    static func record(for item: Item, query: String) -> RememberedItem? {
        switch (item.kind, item.action) {
        case (.file, _), (.folder, _):
            guard let path = item.path else { return nil }
            return RememberedItem(id: item.id, title: item.title, subtitle: item.subtitle,
                                  kind: item.kind == .file ? .file : .folder, target: path)
        case (.url, .open(let url)):
            return RememberedItem(id: item.id, title: item.title, subtitle: item.subtitle, kind: .url, target: url.absoluteString)
        case (.web, .open(let url)):
            return RememberedItem(id: item.id, title: item.title, subtitle: item.subtitle, kind: .web,
                                  target: url.absoluteString,
                                  query: item.searchTexts.dropFirst().first ?? QuickResults.searchText(ofWebID: item.id))
        default:
            return nil
        }
    }

    static func item(from r: RememberedItem) -> Item? {
        switch r.kind {
        case .file, .folder:
            return FileSearcher.makeItem(path: r.target, isDir: r.kind == .folder)
        case .url:
            return URL(string: r.target).map(QuickResults.link(url:))
        case .web:
            guard let q = r.query else { return nil }
            return QuickResults.webBang(q) ?? QuickResults.webSearch(q)
        }
    }

    /// Files opened before MiyuCast remembered them were recorded only by path. Rebuilds what is
    /// needed to show them again (runs off the main thread; apps are skipped, they are in the catalog).
    static func fromLegacyHistory(ids: [String], known: Set<String>) -> [RememberedItem] {
        var out: [RememberedItem] = []
        for id in ids where id.hasPrefix("/") && !id.hasSuffix(".app") && !known.contains(id) {
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: id, isDirectory: &isDir) else { continue }
            let item = FileSearcher.makeItem(path: id, isDir: isDir.boolValue)
            if let r = record(for: item, query: "") { out.append(r) }
        }
        return out
    }

    /// Remembered files and folders that no longer exist (checked off the main thread).
    static func missing(_ items: [RememberedItem]) -> [String] {
        items.filter { ($0.kind == .file || $0.kind == .folder) && !FileManager.default.fileExists(atPath: $0.target) }.map(\.id)
    }
}
