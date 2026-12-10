import Foundation

/// In-memory clipboard history with deduplication, pinning, bounded LRU eviction, fuzzy search
/// and JSON persistence. Pure Foundation (image bytes stay on disk outside MiyuCore).
public final class ClipboardHistory {
    public static let defaultMaxEntries = 100
    public static let defaultMaxImages = 40
    public static let defaultMaxImageBytes = 150 * 1024 * 1024
    public static let maxTextBytes = 512 * 1024

    public private(set) var entries: [ClipboardEntry] = []
    public var maxEntries: Int {
        didSet { maxEntries = max(1, maxEntries) }
    }
    public let maxImages: Int
    public let maxImageBytes: Int

    public init(maxEntries: Int = defaultMaxEntries,
                maxImages: Int = defaultMaxImages,
                maxImageBytes: Int = defaultMaxImageBytes) {
        self.maxEntries = max(1, maxEntries)
        self.maxImages = max(0, maxImages)
        self.maxImageBytes = max(0, maxImageBytes)
    }

    /// Re-enforces entry and image limits after changing `maxEntries`. Returns evicted image names.
    @discardableResult
    public func enforceLimits() -> [String] {
        prune()
    }

    public func entry(id: String) -> ClipboardEntry? {
        entries.first { $0.id == id }
    }

    public func entry(withHash hash: String) -> ClipboardEntry? {
        entries.first { $0.contentHash == hash }
    }

    /// Moves an existing entry with `hash` to the top (updating its timestamp) without creating a duplicate.
    @discardableResult
    public func bumpExisting(hash: String,
                             sourceApp: String? = nil,
                             sourceBundlePath: String? = nil,
                             now: Date = Date()) -> ClipboardEntry? {
        guard let i = entries.firstIndex(where: { $0.contentHash == hash }) else { return nil }
        entries[i].date = now
        if let app = sourceApp, !app.isEmpty { entries[i].sourceApp = app }
        if let path = sourceBundlePath, !path.isEmpty { entries[i].sourceBundlePath = path }
        let updated = entries[i]
        sortEntries()
        return updated
    }

    /// Records copied text. Whitespace-only strings are ignored; duplicates bump to the top.
    @discardableResult
    public func addText(_ rawText: String,
                        hash: String,
                        sourceApp: String? = nil,
                        sourceBundlePath: String? = nil,
                        now: Date = Date()) -> (entry: ClipboardEntry?, evictedImages: [String]) {
        guard !rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return (nil, [])
        }
        let text = Self.truncateUTF8(rawText, maxBytes: Self.maxTextBytes)
        if let bumped = bumpExisting(hash: hash, sourceApp: sourceApp, sourceBundlePath: sourceBundlePath, now: now) {
            return (bumped, [])
        }
        let entry = ClipboardEntry(
            content: .text(text),
            contentHash: hash,
            date: now,
            sourceApp: sourceApp,
            sourceBundlePath: sourceBundlePath,
            pinned: false
        )
        entries.insert(entry, at: 0)
        sortEntries()
        let evicted = prune()
        return (entry, evicted)
    }

    /// Records a copied image already written to disk under `fileName`.
    /// If an identical image hash already exists, bumps the existing entry and marks `fileName` as evicted.
    @discardableResult
    public func addImage(fileName: String,
                         width: Int,
                         height: Int,
                         byteCount: Int,
                         hash: String,
                         sourceApp: String? = nil,
                         sourceBundlePath: String? = nil,
                         now: Date = Date()) -> (entry: ClipboardEntry, evictedImages: [String]) {
        if let bumped = bumpExisting(hash: hash, sourceApp: sourceApp, sourceBundlePath: sourceBundlePath, now: now) {
            let duplicateFile = bumped.imageFileName == fileName ? [] : [fileName]
            return (bumped, duplicateFile)
        }
        let entry = ClipboardEntry(
            content: .image(fileName: fileName, width: width, height: height, byteCount: byteCount),
            contentHash: hash,
            date: now,
            sourceApp: sourceApp,
            sourceBundlePath: sourceBundlePath,
            pinned: false
        )
        entries.insert(entry, at: 0)
        sortEntries()
        let evicted = prune()
        return (entry, evicted)
    }

    /// Removes one entry by id. Returns the image file name to delete from disk, if any.
    @discardableResult
    public func remove(id: String) -> String? {
        guard let i = entries.firstIndex(where: { $0.id == id }) else { return nil }
        let removed = entries.remove(at: i)
        return removed.imageFileName
    }

    /// Removes entries whose image files are missing from disk.
    @discardableResult
    public func removeMissingImages(existingFileNames: Set<String>) -> Int {
        let before = entries.count
        entries.removeAll { entry in
            guard let name = entry.imageFileName else { return false }
            return !existingFileNames.contains(name)
        }
        return before - entries.count
    }

    /// Toggles pinned status of an entry and re-sorts. Returns the new pinned state.
    @discardableResult
    public func togglePin(id: String) -> Bool? {
        guard let i = entries.firstIndex(where: { $0.id == id }) else { return nil }
        entries[i].pinned.toggle()
        let newState = entries[i].pinned
        sortEntries()
        return newState
    }

    /// Clears history (optionally keeping pinned items). Returns evicted image file names.
    @discardableResult
    public func clear(keepPinned: Bool = false) -> [String] {
        var evicted: [String] = []
        if keepPinned {
            entries.removeAll { entry in
                if entry.pinned { return false }
                if let name = entry.imageFileName { evicted.append(name) }
                return true
            }
        } else {
            evicted = entries.compactMap(\.imageFileName)
            entries.removeAll()
        }
        return evicted
    }

    /// Filters entries using MiyuCore's fuzzy matcher. Empty query returns all entries in order.
    public func search(_ query: Query, matcher: FuzzyMatcher = FuzzyMatcher()) -> [ClipboardEntry] {
        if query.isEmpty { return entries }
        var scored: [(entry: ClipboardEntry, score: Float, index: Int)] = []
        scored.reserveCapacity(entries.count)
        for (idx, entry) in entries.enumerated() {
            var best: Float = -.infinity
            for (ti, text) in entry.searchTexts.enumerated() {
                let s = matcher.score(query, SearchKey(text))
                guard s > -.infinity else { continue }
                let penalized = ti == 0 ? s : s - 0.15
                if penalized > best { best = penalized }
            }
            guard best > -.infinity else { continue }
            // Small recency tie-breaker; pinned entries get a subtle nudge on ties.
            let tieBreaker: Float = (entry.pinned ? 0.05 : 0) - Float(idx) * 0.0005
            scored.append((entry, best + tieBreaker, idx))
        }
        scored.sort { a, b in
            if a.score != b.score { return a.score > b.score }
            return a.index < b.index
        }
        return scored.map(\.entry)
    }

    /// Highlights matched characters in an entry's row title.
    public func highlight(_ query: Query, title: String, matcher: FuzzyMatcher = FuzzyMatcher()) -> Set<Int> {
        guard !query.isEmpty else { return [] }
        let bytes = matcher.positions(query, SearchKey(title))
        return Ranker.characterIndices(ofBytes: bytes, in: title)
    }

    // MARK: - Persistence

    private struct DiskPayload: Codable {
        let version: Int
        let entries: [ClipboardEntry]
    }

    public func load(from url: URL) {
        guard let data = try? Data(contentsOf: url),
              let payload = try? JSONDecoder().decode(DiskPayload.self, from: data) else { return }
        entries = payload.entries
        sortEntries()
    }

    public func save(to url: URL) {
        Self.save(entries: entries, to: url)
    }

    public static func save(entries: [ClipboardEntry], to url: URL) {
        let payload = DiskPayload(version: 1, entries: entries)
        guard let data = try? JSONEncoder().encode(payload) else { return }
        let dir = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }

    // MARK: - Internal

    private func sortEntries() {
        entries.sort { a, b in
            if a.pinned != b.pinned { return a.pinned }
            return a.date > b.date
        }
    }

    private func prune() -> [String] {
        var evicted: [String] = []

        // 1. Enforce total entry count (evict oldest unpinned entries first).
        while entries.count > maxEntries, let idx = entries.lastIndex(where: { !$0.pinned }) {
            let removed = entries.remove(at: idx)
            if let name = removed.imageFileName { evicted.append(name) }
        }

        // 2. Enforce image count & total image byte budget (only evicting unpinned images).
        while true {
            let imageCount = entries.reduce(0) { $0 + ($1.isImage ? 1 : 0) }
            let imageBytes = entries.reduce(0) { $0 + $1.imageByteCount }
            guard imageCount > maxImages || imageBytes > maxImageBytes else { break }
            guard let idx = entries.lastIndex(where: { $0.isImage && !$0.pinned }) else { break }
            let removed = entries.remove(at: idx)
            if let name = removed.imageFileName { evicted.append(name) }
        }

        return evicted
    }

    private static func truncateUTF8(_ s: String, maxBytes: Int) -> String {
        guard s.utf8.count > maxBytes else { return s }
        var bytes = 0
        var end = s.startIndex
        while end < s.endIndex {
            let next = s.index(after: end)
            let charBytes = s[end..<next].utf8.count
            if bytes + charBytes > maxBytes { break }
            bytes += charBytes
            end = next
        }
        return String(s[..<end])
    }
}
