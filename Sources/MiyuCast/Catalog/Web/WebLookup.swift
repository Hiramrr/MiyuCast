import Foundation
import MiyuCore

/// The "!" searches whose results MiyuCast shows itself instead of opening the browser:
/// `!imagen …` (a gallery of Google Images) and `!wiki …` (Wikipedia articles; the selected one
/// opens up with its picture and first paragraphs). Also `!dic …`, which shows the same way the
/// definitions in macOS's own dictionaries (offline, see `DictionaryLookup`). Turns what the
/// services return into results. Main thread.
final class WebLookup {
    enum Source {
        case images, wikipedia, dictionary

        var name: String {
            switch self {
            case .images: "Imágenes de Google"
            case .wikipedia: "Wikipedia"
            case .dictionary: "Diccionario"
            }
        }

        /// Typing pause before asking: loading Google's page costs more than a Wikipedia request,
        /// and the dictionaries are on this Mac.
        var delay: TimeInterval {
            switch self {
            case .images: 0.45
            case .wikipedia: 0.25
            case .dictionary: 0.1
            }
        }
    }

    /// What is shown for a result besides its row: the picture in the preview (images), or the
    /// picture and first paragraphs under the row (articles).
    enum Detail {
        case image(path: String, site: String)
        case article(text: String, image: String?)
        /// `!dic …`: the definitions, shown beside the list of words.
        case definition(text: String, dictionary: String)
    }

    struct Outcome {
        let items: [Item]
        /// Shown in the status line instead of the result count ("Google pide verificación").
        let message: String?
        let isGallery: Bool
        /// Wikipedia articles: listed with the selected one opened up (`ArticleListView`).
        var isArticles = false
        /// Dictionary entries: the words on the left, the definition on the right.
        var isDictionary = false
    }

    static let idPrefix = "webresult:"
    static let dictionaryPrefix = idPrefix + "dict:"

    private let wikipedia = WikipediaSearch()
    private let google = GoogleImageSearch()
    private var details: [String: Detail] = [:]
    private var generation = 0
    /// What was typed when Google asked for the check, to search it again once passed.
    private var blockedText = ""
    /// Google's check was passed: the text to search again.
    var onVerified: ((String) -> Void)?

    init() {
        google.onVerified = { [weak self] in
            guard let self else { return }
            self.onVerified?(self.blockedText)
        }
    }

    func detail(for id: String) -> Detail? { details[id] }

    /// `more` is the row that opens the same search in the browser; it goes after the results.
    func search(_ source: Source, _ query: String, more: Item, completion: @escaping (Outcome) -> Void) {
        cancel()
        generation += 1
        let gen = generation
        details.removeAll()
        WebThumbs.purgeOld()
        switch source {
        case .wikipedia:
            wikipedia.search(query) { [weak self] articles in
                guard let self, self.generation == gen else { return }
                guard let articles else {
                    completion(Outcome(items: [more], message: "No se pudo consultar Wikipedia", isGallery: false))
                    return
                }
                WebThumbs.fetch(articles.map { $0.thumbnail ?? "" }) { [weak self] paths in
                    guard let self, self.generation == gen else { return }
                    let items = zip(articles, paths).map { self.item(for: $0, thumbnail: $1) }
                    completion(Outcome(items: items + [more], message: items.isEmpty ? "Nada en Wikipedia" : nil,
                                       isGallery: false, isArticles: !items.isEmpty))
                }
            }
        case .dictionary:
            DictionaryLookup.queue.async {
                let entries = DictionaryLookup.lookup(query)
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.generation == gen else { return }
                    let items = entries.enumerated().map { self.item(for: $1, index: $0) }
                    completion(Outcome(items: items + [more], message: items.isEmpty ? "No está en los diccionarios" : nil,
                                       isGallery: false, isArticles: !items.isEmpty, isDictionary: !items.isEmpty))
                }
            }
        case .images:
            google.search(query) { [weak self] outcome in
                guard let self, self.generation == gen else { return }
                switch outcome {
                case .images(let images):
                    WebThumbs.fetch(images.map(\.thumbnail)) { [weak self] paths in
                        guard let self, self.generation == gen else { return }
                        let items = zip(images, paths).enumerated().compactMap { i, pair in
                            pair.1.map { self.item(for: pair.0, index: i, thumbnail: $0) }
                        }
                        let tail = Self.moreTile(from: more)
                        completion(Outcome(items: items + [tail], message: items.isEmpty ? "No llegaron imágenes" : nil,
                                           isGallery: !items.isEmpty))
                    }
                case .blocked:
                    self.blockedText = more.searchTexts.dropFirst().first ?? ""
                    completion(Outcome(items: [verifyItem(), more], message: "Google pide comprobar que no eres un robot", isGallery: false))
                case .failed:
                    completion(Outcome(items: [more], message: "No se pudo cargar Imágenes de Google", isGallery: false))
                }
            }
        }
    }

    func cancel() {
        generation += 1
        wikipedia.cancel()
        google.cancel()
    }

    // MARK: - Results

    private func item(for a: WikipediaSearch.Article, thumbnail: String?) -> Item {
        let id = Self.idPrefix + "wiki:" + a.url.absoluteString
        let firstSentence = a.extract.split(separator: "\n").first.map(String.init) ?? ""
        details[id] = .article(text: a.extract.isEmpty ? a.description : a.extract, image: thumbnail)
        return Item(id: id, title: a.title, subtitle: a.description.isEmpty ? firstSentence : a.description, kind: .web,
                    icon: thumbnail.map(IconSpec.imageFile) ?? .logo("wikipedia"), action: .open(a.url))
    }

    private func item(for e: DictionaryLookup.Entry, index: Int) -> Item {
        let id = Self.dictionaryPrefix + "\(index):" + e.headword
        details[id] = .definition(text: e.text, dictionary: e.dictionary)
        return Item(id: id, title: e.headword, subtitle: e.label, kind: .web,
                    icon: .file("/System/Applications/Dictionary.app"),
                    action: DictionaryLookup.url(for: e.headword).map(Action.open) ?? .copy(e.headword))
    }

    private func item(for img: GoogleImageSearch.Image, index: Int, thumbnail: String) -> Item {
        let id = Self.idPrefix + "img:\(index):" + img.page.absoluteString
        details[id] = .image(path: thumbnail, site: img.site)
        return Item(id: id, title: img.title, subtitle: img.site, kind: .web, icon: .imageFile(thumbnail), action: .open(img.page))
    }

    /// The last tile of the gallery: the same search in the browser, with more pictures.
    private static func moreTile(from more: Item) -> Item {
        Item(id: more.id, title: "Ver más", subtitle: "Ver más en Google", kind: .web,
             aliases: Array(more.searchTexts.dropFirst()), icon: .logo("google"), action: more.action)
    }

    private func verifyItem() -> Item {
        Item(id: Self.idPrefix + "verify", title: "Comprobar en Google que no eres un robot",
             subtitle: "Se abre la página de Google; al pasarla, vuelve a buscar", kind: .web,
             icon: .logo("google"), action: .run { [weak self] in self?.google.showVerification() })
    }
}
