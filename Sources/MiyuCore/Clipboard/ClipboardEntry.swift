import Foundation

/// Payload stored for one clipboard entry: either plain text or metadata pointing to a PNG on disk.
public enum ClipboardContent: Codable, Equatable, Sendable {
    case text(String)
    case image(fileName: String, width: Int, height: Int, byteCount: Int)
}

/// One entry in MiyuCast's clipboard history. Pure Foundation model (no AppKit).
public struct ClipboardEntry: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let content: ClipboardContent
    public let contentHash: String
    public var date: Date
    public var sourceApp: String?
    public var sourceBundlePath: String?
    public var pinned: Bool

    public init(id: String = UUID().uuidString,
                content: ClipboardContent,
                contentHash: String,
                date: Date = Date(),
                sourceApp: String? = nil,
                sourceBundlePath: String? = nil,
                pinned: Bool = false) {
        self.id = id
        self.content = content
        self.contentHash = contentHash
        self.date = date
        self.sourceApp = sourceApp
        self.sourceBundlePath = sourceBundlePath
        self.pinned = pinned
    }

    public var isImage: Bool {
        if case .image = content { return true }
        return false
    }

    public var imageFileName: String? {
        if case .image(let fileName, _, _, _) = content { return fileName }
        return nil
    }

    public var imageByteCount: Int {
        if case .image(_, _, _, let bytes) = content { return bytes }
        return 0
    }

    public var textValue: String? {
        if case .text(let s) = content { return s }
        return nil
    }

    /// Single-line title suitable for a launcher row.
    public var titlePreview: String {
        switch content {
        case .text(let s):
            return Self.singleLinePreview(s, maxLength: 140)
        case .image(_, let w, let h, _):
            return "Imagen \(w) × \(h)"
        }
    }

    /// Searchable strings for fuzzy filtering (title first, then source app and type keywords).
    public var searchTexts: [String] {
        var out: [String] = []
        switch content {
        case .text(let s):
            out.append(titlePreview)
            // Also index up to the first 1000 chars of the raw text so multi-line snippets match.
            if s.count > 140 {
                out.append(String(s.prefix(1000)))
            }
            if let app = sourceApp, !app.isEmpty { out.append(app) }
            out.append("texto")
            if Self.looksLikeURL(s) {
                out.append("enlace")
                out.append("url")
            }
        case .image(_, let w, let h, _):
            out.append("Imagen \(w) × \(h)")
            if let app = sourceApp, !app.isEmpty { out.append(app) }
            out.append("imagen")
            out.append("image")
            out.append("foto")
            out.append("captura")
            out.append("png")
        }
        return out
    }

    public static func singleLinePreview(_ text: String, maxLength: Int = 140) -> String {
        var out = ""
        out.reserveCapacity(min(text.count, maxLength))
        var lastWasSpace = true
        for ch in text {
            if ch.isWhitespace || ch.isNewline {
                if !lastWasSpace {
                    out.append(" ")
                    lastWasSpace = true
                }
            } else {
                out.append(ch)
                lastWasSpace = false
            }
            if out.count >= maxLength { break }
        }
        if out.hasSuffix(" ") { out.removeLast() }
        if text.count > maxLength && out.count >= maxLength {
            out = String(out.prefix(maxLength - 1)) + "…"
        }
        return out
    }

    public static func looksLikeURL(_ s: String) -> Bool {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !t.contains(where: \.isWhitespace) else { return false }
        return t.hasPrefix("https://") || t.hasPrefix("http://")
    }
}
