import Foundation
import MiyuCore

/// Finds installed apps and the names they show in the user's languages.
enum AppScanner {
    static var roots: [String] {
        ["/Applications", "/System/Applications", NSHomeDirectory() + "/Applications",
         "/System/Library/CoreServices/Applications"]
    }
    static let extras = ["/System/Library/CoreServices/Finder.app"]

    /// Language codes the user reads besides the primary one ("es" for es-MX, etc.).
    static let extraLanguages: [String] = {
        var codes: [String] = []
        for l in Locale.preferredLanguages {
            let code = String(l.prefix { $0 != "-" && $0 != "_" })
            if !codes.contains(code) { codes.append(code) }
        }
        if !codes.contains("es") { codes.append("es") }
        return Array(codes.prefix(4))
    }()

    /// App names in other languages, read from InfoPlist.loctable (system apps) or
    /// <lang>.lproj/InfoPlist.strings (third-party apps). Lets "calculadora" find Calculator.
    static func localizedNames(_ appPath: String) -> [String] {
        let res = appPath + "/Contents/Resources"
        let fm = FileManager.default
        var names: [String] = []
        func pick(_ d: [String: Any]?) {
            guard let d else { return }
            if let n = (d["CFBundleDisplayName"] ?? d["CFBundleName"]) as? String, !n.isEmpty, !names.contains(n) { names.append(n) }
        }
        if let data = fm.contents(atPath: res + "/InfoPlist.loctable"),
           let table = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] {
            for lang in extraLanguages {
                let key = table.keys.first { $0 == lang } ?? table.keys.sorted().first { $0.hasPrefix(lang + "_") || $0.hasPrefix(lang + "-") }
                if let key { pick(table[key] as? [String: Any]) }
            }
        } else if let dirs = try? fm.contentsOfDirectory(atPath: res) {
            for lang in extraLanguages {
                if let dir = dirs.first(where: { $0 == lang + ".lproj" }) ?? dirs.sorted().first(where: { $0.hasPrefix(lang + "_") && $0.hasSuffix(".lproj") }) {
                    pick(NSDictionary(contentsOfFile: res + "/" + dir + "/InfoPlist.strings") as? [String: Any])
                }
            }
        }
        return names
    }

    /// Cheap change detector: modification dates of the app folders.
    static func signature() -> String {
        (roots + roots.map { $0 + "/Utilities" }).map { p -> String in
            let d = (try? FileManager.default.attributesOfItem(atPath: p)[.modificationDate] as? Date) ?? nil
            return String(d?.timeIntervalSince1970 ?? 0)
        }.joined(separator: "|")
    }

    static func scan() -> [Item] {
        let fm = FileManager.default
        var seen = Set<String>()
        var found: [(path: String, name: String, base: String)] = []

        func add(_ path: String) {
            guard seen.insert(path).inserted else { return }
            let base = String((path as NSString).lastPathComponent.dropLast(4))
            var name = fm.displayName(atPath: path)
            if name.hasSuffix(".app") { name = String(name.dropLast(4)) }
            found.append((path, name, base))
        }

        func walk(_ dir: String, depth: Int) {
            guard let entries = try? fm.contentsOfDirectory(atPath: dir) else { return }
            for e in entries.sorted() where !e.hasPrefix(".") {
                let full = dir + "/" + e
                if e.hasSuffix(".app") { add(full) }
                else if depth > 0 {
                    var isDir: ObjCBool = false
                    if fm.fileExists(atPath: full, isDirectory: &isDir), isDir.boolValue { walk(full, depth: depth - 1) }
                }
            }
        }
        for r in roots { walk(r, depth: 2) }
        for e in extras where fm.fileExists(atPath: e) { add(e) }

        // Two apps with the same visible name (e.g. "Siri" and "Siri AI"): show file names instead.
        var nameCount: [String: Int] = [:]
        for f in found { nameCount[f.name.lowercased(), default: 0] += 1 }
        var titles = Set<String>()
        var out: [Item] = []
        out.reserveCapacity(found.count)
        for f in found {
            let title = nameCount[f.name.lowercased()]! > 1 ? f.base : f.name
            guard titles.insert(title.lowercased()).inserted else { continue }
            let parent = (f.path as NSString).deletingLastPathComponent
            out.append(Item(id: f.path, title: title, subtitle: (parent as NSString).abbreviatingWithTildeInPath,
                            kind: .app, aliases: [f.base, f.name] + autoreleasepool { localizedNames(f.path) }, icon: .file(f.path),
                            action: .openApp(URL(fileURLWithPath: f.path)), path: f.path))
        }
        return out
    }
}
