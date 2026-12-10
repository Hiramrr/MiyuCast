import Darwin
import Foundation

/// The names an app shows in the user's other languages, so "calculadora" finds Calculator.
enum LocalizedAppNames {
    /// Language codes the user reads besides the primary one ("es" for es-MX, etc.).
    static let languages: [String] = {
        var codes: [String] = []
        for l in Locale.preferredLanguages {
            let code = String(l.prefix { $0 != "-" && $0 != "_" })
            if !codes.contains(code) { codes.append(code) }
        }
        if !codes.contains("es") { codes.append("es") }
        return Array(codes.prefix(4))
    }()

    /// Lists only `*.lproj` directory names inside `dir` using `readdir` (avoids allocating
    /// Strings for hundreds/thousands of non-lproj resources in large bundles).
    private static func lprojDirs(in dir: String) -> [String] {
        guard let dp = opendir(dir) else { return [] }
        defer { closedir(dp) }
        var out: [String] = []
        while let ent = readdir(dp) {
            let nameLen = Int(ent.pointee.d_namlen)
            guard nameLen > 6, nameLen < 1024 else { continue }
            let ok = withUnsafePointer(to: &ent.pointee.d_name) { ptr -> String? in
                ptr.withMemoryRebound(to: UInt8.self, capacity: nameLen + 1) { buf in
                    // Check suffix ".lproj" (0x2E 0x6C 0x70 0x72 0x6F 0x6A) without allocating.
                    let o = nameLen - 6
                    guard buf[o] == 0x2E, buf[o + 1] == 0x6C, buf[o + 2] == 0x70,
                          buf[o + 3] == 0x72, buf[o + 4] == 0x6F, buf[o + 5] == 0x6A else { return nil }
                    return String(decoding: UnsafeBufferPointer(start: buf, count: nameLen), as: UTF8.self)
                }
            }
            if let ok { out.append(ok) }
        }
        return out
    }

    /// App names in other languages, read from InfoPlist.loctable (system apps) or
    /// <lang>.lproj/InfoPlist.strings (third-party apps). Lets "calculadora" find Calculator.
    static func of(_ appPath: String) -> [String] {
        let res = appPath + "/Contents/Resources"
        var names: [String] = []
        func pick(_ d: [String: Any]?) {
            guard let d else { return }
            if let n = (d["CFBundleDisplayName"] ?? d["CFBundleName"]) as? String, !n.isEmpty, !names.contains(n) { names.append(n) }
        }
        let loctablePath = res + "/InfoPlist.loctable"
        if access(loctablePath, R_OK) == 0,
           let data = FileManager.default.contents(atPath: loctablePath),
           let table = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] {
            for lang in languages {
                if let exact = table[lang] as? [String: Any] {
                    pick(exact)
                } else {
                    let prefixUnder = lang + "_"
                    let prefixDash = lang + "-"
                    var bestKey: String?
                    for k in table.keys where k.hasPrefix(prefixUnder) || k.hasPrefix(prefixDash) {
                        if bestKey == nil || k < bestKey! { bestKey = k }
                    }
                    if let bestKey { pick(table[bestKey] as? [String: Any]) }
                }
            }
            return names
        }

        let dirs = lprojDirs(in: res)
        guard !dirs.isEmpty else { return names }
        for lang in languages {
            let exact = lang + ".lproj"
            var match: String?
            if dirs.contains(exact) {
                match = exact
            } else {
                let prefixUnder = lang + "_"
                let prefixDash = lang + "-"
                for d in dirs where d.hasPrefix(prefixUnder) || d.hasPrefix(prefixDash) {
                    if match == nil || d < match! { match = d }
                }
            }
            if let match {
                let stringsPath = res + "/" + match + "/InfoPlist.strings"
                if access(stringsPath, R_OK) == 0 {
                    pick(NSDictionary(contentsOfFile: stringsPath) as? [String: Any])
                }
            }
        }
        return names
    }
}
