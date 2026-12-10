import Darwin
import Foundation
import MiyuCore

/// Instant filesystem browser when the user types a path starting with `/` or `~`.
/// Uses `opendir`/`readdir` so listing a directory stays sub-millisecond and skips Spotlight.
enum PathBrowser {
    static let maxResults = 40

    static func isPathQuery(_ trimmed: String) -> Bool {
        trimmed == "~" || trimmed.hasPrefix("~/") || trimmed.hasPrefix("/")
    }

    /// Abbreviated path ready to drop into the search field on Tab completion.
    /// Folders get a trailing `/` so pressing Tab dives straight into their contents.
    static func completionText(for item: Item) -> String? {
        guard let path = item.path else { return nil }
        var display = (path as NSString).abbreviatingWithTildeInPath
        if item.kind == .folder, !display.hasSuffix("/") { display += "/" }
        return display
    }

    static func list(_ trimmed: String, matcher: FuzzyMatcher = FuzzyMatcher()) -> [Item] {
        let expanded = expandTilde(trimmed)
        let directory: String
        let filter: String

        if trimmed == "~" || expanded.hasSuffix("/") {
            directory = expanded.count > 1 && expanded.hasSuffix("/") ? String(expanded.dropLast()) : expanded
            filter = ""
        } else {
            let ns = expanded as NSString
            let parent = ns.deletingLastPathComponent
            directory = parent.isEmpty ? "/" : parent
            filter = ns.lastPathComponent
        }

        let showHidden = filter.hasPrefix(".")
        guard let dp = opendir(directory) else { return [] }
        defer { closedir(dp) }

        let filterQuery = filter.isEmpty ? nil : Query(filter)
        let filterLower = filter.lowercased()
        let basePrefix = directory == "/" ? "/" : directory + "/"

        var entries: [(name: String, path: String, isDir: Bool, score: Float)] = []
        entries.reserveCapacity(64)

        while let ent = readdir(dp) {
            let nameLen = Int(ent.pointee.d_namlen)
            guard nameLen > 0, nameLen < 1024 else { continue }
            let name: String? = withUnsafePointer(to: &ent.pointee.d_name) { ptr in
                ptr.withMemoryRebound(to: UInt8.self, capacity: nameLen + 1) { buf in
                    // Always skip "." and "..". Skip dotfiles unless the user typed a leading ".".
                    if buf[0] == 0x2E {
                        if nameLen == 1 || (nameLen == 2 && buf[1] == 0x2E) { return nil }
                        if !showHidden { return nil }
                    }
                    return String(decoding: UnsafeBufferPointer(start: buf, count: nameLen), as: UTF8.self)
                }
            }
            guard let name else { continue }

            let score: Float
            if let q = filterQuery {
                let s = matcher.score(q, SearchKey(name))
                guard s > -.infinity else { continue }
                let lower = name.lowercased()
                let exactBoost: Float = lower == filterLower ? 10 : (lower.hasPrefix(filterLower) ? 2 : 0)
                score = s + exactBoost
            } else {
                score = 0
            }

            let fullPath = basePrefix + name
            let dtype = ent.pointee.d_type
            let isDir: Bool
            if dtype == DT_DIR {
                isDir = true
            } else if dtype == DT_LNK || dtype == DT_UNKNOWN {
                var st = stat()
                isDir = stat(fullPath, &st) == 0 && (st.st_mode & S_IFMT) == S_IFDIR
            } else {
                isDir = false
            }

            // Treat `.app` bundles as apps/files rather than traversable folders unless explicitly entered.
            let isAppBundle = isDir && name.hasSuffix(".app")
            entries.append((name, fullPath, isDir && !isAppBundle, score))
        }

        if filterQuery != nil {
            entries.sort { a, b in
                if a.score != b.score { return a.score > b.score }
                if a.isDir != b.isDir { return a.isDir }
                return a.name.localizedStandardCompare(b.name) == .orderedAscending
            }
        } else {
            entries.sort { a, b in
                if a.isDir != b.isDir { return a.isDir }
                return a.name.localizedStandardCompare(b.name) == .orderedAscending
            }
        }

        return entries.prefix(maxResults).map { entry in
            if entry.name.hasSuffix(".app") {
                let title = String(entry.name.dropLast(4))
                let parent = (entry.path as NSString).deletingLastPathComponent
                return Item(id: entry.path, title: title, subtitle: (parent as NSString).abbreviatingWithTildeInPath,
                            kind: .app, icon: .file(entry.path),
                            action: .openApp(URL(fileURLWithPath: entry.path)), path: entry.path)
            }
            return FileSearcher.makeItem(path: entry.path, isDir: entry.isDir)
        }
    }

    private static func expandTilde(_ path: String) -> String {
        if path == "~" { return NSHomeDirectory() }
        if path.hasPrefix("~/") { return NSHomeDirectory() + String(path.dropFirst(1)) }
        return path
    }
}
