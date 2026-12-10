import Darwin
import Foundation
import MiyuCore

/// Finds installed apps. Their names in other languages come from `LocalizedAppNames`; the
/// result is kept on disk by `AppCatalogCache`.
enum AppScanner {
    static let defaultRoots: [String] = [
        "/Applications", "/System/Applications", NSHomeDirectory() + "/Applications",
        "/System/Library/CoreServices/Applications"
    ]

    static var roots: [String] {
        var list = defaultRoots
        for custom in Preferences.customAppFolders {
            let expanded = (custom as NSString).expandingTildeInPath
            if !expanded.isEmpty && !list.contains(expanded) { list.append(expanded) }
        }
        return list
    }
    static let extras = ["/System/Library/CoreServices/Finder.app"]

    /// Cheap change detector: modification dates of the app folders + active languages.
    static func signature() -> String {
        let mtimes = (roots + roots.map { $0 + "/Utilities" }).map { p -> String in
            var st = stat()
            guard stat(p, &st) == 0 else { return "0" }
            return "\(st.st_mtimespec.tv_sec).\(st.st_mtimespec.tv_nsec)"
        }.joined(separator: "|")
        let langs = (Locale.preferredLanguages.first ?? "") + ":" + LocalizedAppNames.languages.joined(separator: ",")
        return mtimes + "#" + langs
    }

    static func scan() -> [Item] {
        let fm = FileManager.default
        var seen = Set<String>()
        var found: [(path: String, name: String, base: String)] = []

        func add(_ path: String) {
            guard seen.insert(path).inserted else { return }
            let base = String((path as NSString).lastPathComponent.dropLast(4))
            var name = autoreleasepool { fm.displayName(atPath: path) }
            if name.hasSuffix(".app") { name = String(name.dropLast(4)) }
            found.append((path, name, base))
        }

        func walk(_ dir: String, depth: Int) {
            guard let dp = opendir(dir) else { return }
            var entries: [(name: String, isDir: Bool)] = []
            while let ent = readdir(dp) {
                let nameLen = Int(ent.pointee.d_namlen)
                guard nameLen > 0, nameLen < 1024 else { continue }
                let dtype = ent.pointee.d_type
                let name: String? = withUnsafePointer(to: &ent.pointee.d_name) { ptr in
                    ptr.withMemoryRebound(to: UInt8.self, capacity: nameLen + 1) { buf in
                        if buf[0] == 0x2E { return nil }   // skip hidden entries, "." and ".."
                        return String(decoding: UnsafeBufferPointer(start: buf, count: nameLen), as: UTF8.self)
                    }
                }
                guard let name else { continue }
                let isDir: Bool
                if dtype == DT_DIR {
                    isDir = true
                } else if dtype == DT_LNK || dtype == DT_UNKNOWN {
                    var st = stat()
                    isDir = stat(dir + "/" + name, &st) == 0 && (st.st_mode & S_IFMT) == S_IFDIR
                } else {
                    isDir = false
                }
                entries.append((name, isDir))
            }
            closedir(dp)
            entries.sort { $0.name < $1.name }
            for e in entries {
                let full = dir + "/" + e.name
                if e.name.hasSuffix(".app") { add(full) }
                else if depth > 0 && e.isDir { walk(full, depth: depth - 1) }
            }
        }
        for r in roots { walk(r, depth: 2) }
        for e in extras where access(e, F_OK) == 0 { add(e) }

        // Two apps with the same visible name (e.g. "Siri" and "Siri AI"): show file names instead.
        var nameCount: [String: Int] = [:]
        nameCount.reserveCapacity(found.count)
        for f in found { nameCount[f.name.lowercased(), default: 0] += 1 }
        var titles = Set<String>()
        titles.reserveCapacity(found.count)
        var out: [Item] = []
        out.reserveCapacity(found.count)
        for f in found {
            let title = nameCount[f.name.lowercased()]! > 1 ? f.base : f.name
            guard titles.insert(title.lowercased()).inserted else { continue }
            let parent = (f.path as NSString).deletingLastPathComponent
            out.append(Item(id: f.path, title: title, subtitle: (parent as NSString).abbreviatingWithTildeInPath,
                            kind: .app, aliases: [f.base, f.name] + autoreleasepool { LocalizedAppNames.of(f.path) }, icon: .file(f.path),
                            action: .openApp(URL(fileURLWithPath: f.path)), path: f.path))
        }
        return out
    }
}
