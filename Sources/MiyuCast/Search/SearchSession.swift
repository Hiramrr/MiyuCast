import Foundation
import MiyuCore

/// Turns what is typed into the list of results: the in-memory ranking first (instant), then the
/// quick results (calculation, link, web search) and, after a short pause in typing, Spotlight.
/// Main thread only. The launcher shows whatever it publishes through `onResults`.
final class SearchSession {
    struct Results {
        let items: [Item]
        /// Results for the status line (the trailing web search is not counted).
        let count: Int
        /// True when results were added to the same query (Spotlight landed): keep the selection.
        let isUpdate: Bool
        /// Pictures (`!imagen …`): shown as a gallery instead of a list.
        var isGallery = false
        /// Wikipedia articles (`!wiki …`): the selected one opens up under its row.
        var isArticles = false
        /// Dictionary entries (`!dic …`): the words on the left, the definition on the right.
        var isDictionary = false
    }

    /// Spotlight is only asked after a short pause in typing.
    static let fileSearchDelay: TimeInterval = 0.08
    /// 10 ms tolerance (>10% of the debounce) lets macOS coalesce timers without noticeable lag.
    static let fileSearchTolerance: TimeInterval = 0.01
    /// Rows handed to the list (it draws only those on screen).
    static let maxListedRows = 300

    let engine: SearchEngine
    var onResults: ((Results) -> Void)?
    private(set) var query = Query("")
    private(set) var isPathMode = false
    private(set) var searchingFiles = false

    /// `!imagen …` / `!wiki …` being looked up on the web.
    private(set) var searchingWeb: WebLookup.Source?
    private var webMessage: String?
    private var isGallery = false
    private var isArticles = false
    private var isDictionary = false
    private let web = WebLookup()
    private var webTimer: Timer?

    private let files = FileSearcher()
    private let pathMatcher = FuzzyMatcher()
    private var fileTimer: Timer?
    private var mainItems: [Item] = []
    private var fileItems: [Item] = []
    /// Every file Spotlight matched, including those not listed.
    private var fileTotal = 0
    private var tailItems: [Item] = []
    private var lastMicros: Double = 0
    private var resultCount = 0

    /// Google's "not a robot" check was passed: the text to search again (see `WebLookup`).
    var onWebVerified: ((String) -> Void)?

    init(engine: SearchEngine) {
        self.engine = engine
        web.onVerified = { [weak self] in self?.onWebVerified?($0) }
    }

    /// Searches `text`. With an empty text, lists the `recents` most used items.
    func update(_ text: String, recents: Int) {
        query = Query(text)
        fileItems = []
        fileTotal = 0
        tailItems = []
        webMessage = nil
        isGallery = false
        isArticles = false
        isDictionary = false
        cancel()

        let trimmed = text.trimmingCharacters(in: .whitespaces)
        isPathMode = Preferences.pathBrowserEnabled && PathBrowser.isPathQuery(trimmed)

        let t0 = DispatchTime.now().uptimeNanoseconds
        if isPathMode {
            mainItems = PathBrowser.list(trimmed, matcher: pathMatcher)
        } else if Preferences.webFeaturesEnabled, let hints = QuickResults.bangSuggestions(trimmed) {
            mainItems = hints   // "!", "!ima": which bangs there are
        } else if query.isEmpty {
            mainItems = (Preferences.learningEnabled && Preferences.showRecentsWhenEmpty) ? engine.recents(recents) : []
        } else {
            mainItems = engine.rank(query)
        }
        lastMicros = Double(DispatchTime.now().uptimeNanoseconds - t0) / 1000

        if !trimmed.isEmpty, !isPathMode, !trimmed.hasPrefix("!") || trimmed.contains(" ") {
            if Preferences.calculatorEnabled, let calc = QuickResults.calculation(trimmed) { mainItems.insert(calc, at: 0) }
            else if Preferences.unitConverterEnabled, let conv = QuickResults.conversion(trimmed) { mainItems.insert(conv, at: 0) }
            var bang: Item?
            if Preferences.webFeaturesEnabled {
                if Preferences.directLinksEnabled, let link = QuickResults.link(trimmed) { mainItems.insert(link, at: 0) }
                bang = QuickResults.webBang(trimmed)
                if let bang, trimmed.hasPrefix("!") {
                    mainItems = [bang]   // "!imagen gatos" asks for exactly that search
                    if let lookup = QuickResults.inlineLookup(trimmed) { scheduleWebLookup(lookup.source, lookup.query, more: bang) }
                    publish(isUpdate: false)
                    return
                }
                if let bang { mainItems.insert(bang, at: 0) }
                // Skip duplicate fallback when the user explicitly used a bang for the same engine.
                let enginePrefix = "bang:\(Preferences.defaultSearchEngine.name.lowercased()):"
                if bang?.id.hasPrefix(enginePrefix) != true, let fallback = QuickResults.webSearch(trimmed) {
                    tailItems = [fallback]
                }
            }
            if Preferences.fileSearchEnabled, trimmed.count >= 2, bang == nil { scheduleFileSearch(trimmed) }
        }
        publish(isUpdate: false)
    }

    /// Drops a pending or running Spotlight search.
    func cancel() {
        files.cancel()
        fileTimer?.invalidate()
        searchingFiles = false
        webTimer?.invalidate()
        web.cancel()
        searchingWeb = nil
    }

    /// What the preview shows for a web result (the picture, the article's first paragraphs).
    func webDetail(for id: String) -> WebLookup.Detail? { web.detail(for: id) }

    /// Matched letters of `item`'s title, computed lazily for the rows that draw; nil without a query.
    var highlighter: ((Item) -> Set<Int>)? {
        guard !query.isEmpty, !isPathMode else { return nil }
        let q = query
        return { [engine] item in engine.highlight(q, item) }
    }

    var statusText: String {
        let n = resultCount
        if query.isEmpty { return n == 0 ? "Escribe para buscar" : "Lo que más usas" }
        if let source = searchingWeb { return "Buscando en \(source.name)…" }
        if let webMessage { return webMessage }
        if isGallery { return "\(n - 1) \(n == 2 ? "imagen" : "imágenes") · Google" }
        if searchingFiles {
            return n == 0 ? "Buscando archivos…" : "\(n) resultado\(n == 1 ? "" : "s") · Buscando archivos…"
        }
        let speed = lastMicros < 1000 ? String(format: "%.0f µs", lastMicros) : String(format: "%.1f ms", lastMicros / 1000)
        if isPathMode {
            return "\(n) elemento\(n == 1 ? "" : "s") · \(speed)"
        }
        return "\(n) resultado\(n == 1 ? "" : "s") · \(speed)"
    }

    private func scheduleWebLookup(_ source: WebLookup.Source, _ text: String, more: Item) {
        searchingWeb = source
        webTimer = Timer.scheduledTimer(withTimeInterval: source.delay, repeats: false) { [weak self] _ in
            self?.web.search(source, text, more: more) { [weak self] outcome in
                guard let self else { return }
                self.searchingWeb = nil
                self.mainItems = outcome.items
                self.webMessage = outcome.message
                self.isGallery = outcome.isGallery
                self.isArticles = outcome.isArticles
                self.isDictionary = outcome.isDictionary
                self.publish(isUpdate: true)
            }
        }
        webTimer?.tolerance = Self.fileSearchTolerance
    }

    private func scheduleFileSearch(_ text: String) {
        searchingFiles = true
        fileTimer = Timer.scheduledTimer(withTimeInterval: Self.fileSearchDelay, repeats: false) { [weak self] _ in
            self?.files.search(text) { [weak self] found in
                guard let self else { return }
                self.searchingFiles = false
                self.fileItems = found.items
                self.fileTotal = found.total
                self.publish(isUpdate: true)
            }
        }
        fileTimer?.tolerance = Self.fileSearchTolerance
    }

    /// Orders the results by how closely their name matches (see `MatchTier`), right after the
    /// quick results (calculation, link, bang): "sus" puts sus.jpg before Suspender, "coco" puts
    /// Coco.md before apps that only hold the letters scattered. Spotlight's files land below the
    /// in-memory ranking otherwise, however close their name is. Within a tier the ranking order
    /// stays, and what was picked before for this very query counts as an exact match.
    private func closestFirst(_ items: [Item]) -> [Item] {
        guard !query.isEmpty, !isPathMode else { return items }
        func isQuick(_ item: Item) -> Bool { [.calc, .web, .url].contains(item.kind) }
        let leading = items.prefix { isQuick($0) }
        let rest = items.dropFirst(leading.count)
        let learned = engine.learnedIDs(for: query)
        let q = query
        let tiered = rest.enumerated().map { offset, item -> (tier: MatchTier, offset: Int, item: Item) in
            let tier: MatchTier = isQuick(item) ? .scattered : learned.contains(item.id) ? .exact : MatchTier.of(item, typed: q)
            return (tier, offset, item)
        }
        let sorted = tiered.sorted { ($0.tier, $0.offset) < ($1.tier, $1.offset) }
        return Array(leading) + sorted.map(\.item)
    }

    private func publish(isUpdate: Bool) {
        // Remembered files, links and searches are already in the main results: drop the
        // copies Spotlight and the quick results bring.
        var seen = Set<String>()
        seen.reserveCapacity(mainItems.count + fileItems.count + tailItems.count)
        let all = closestFirst((mainItems + fileItems + tailItems).filter { seen.insert($0.id).inserted })
        let tailIDs = Set(tailItems.map(\.id))
        // Files Spotlight matched beyond the listed ones still count ("251 resultados").
        resultCount = all.filter { !tailIDs.contains($0.id) }.count + max(0, fileTotal - fileItems.count)
        onResults?(Results(items: Array(all.prefix(Self.maxListedRows)), count: resultCount, isUpdate: isUpdate,
                           isGallery: isGallery, isArticles: isArticles, isDictionary: isDictionary))
    }
}
