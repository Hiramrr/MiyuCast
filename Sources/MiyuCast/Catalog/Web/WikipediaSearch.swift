import Foundation

/// "!wiki alan turing": Wikipedia's search API, in one request that also brings each article's
/// first paragraphs (for the preview) and a thumbnail.
final class WikipediaSearch {
    struct Article {
        let title: String
        let description: String
        let extract: String
        let url: URL
        let thumbnail: String?
    }

    /// MiyuCast speaks Spanish, so its Wikipedia (and Google's page language) is the Spanish one.
    static let language = "es"

    private var task: URLSessionDataTask?

    /// Calls back on the main thread; nil when the request failed.
    func search(_ query: String, limit: Int = 8, completion: @escaping ([Article]?) -> Void) {
        cancel()
        var comps = URLComponents(string: "https://\(Self.language).wikipedia.org/w/api.php")!
        comps.queryItems = [
            ("action", "query"), ("format", "json"), ("formatversion", "2"), ("redirects", "1"),
            ("generator", "search"), ("gsrsearch", query), ("gsrlimit", String(limit)),
            ("prop", "extracts|pageimages|description"),
            ("exintro", "1"), ("explaintext", "1"), ("exsentences", "5"), ("exlimit", "max"),
            ("piprop", "thumbnail"), ("pithumbsize", "400"), ("pilimit", "max"),
        ].map { URLQueryItem(name: $0.0, value: $0.1) }
        guard let url = comps.url else { completion(nil); return }
        let t = WebThumbs.session.dataTask(with: url) { data, response, _ in
            let articles = data.flatMap { (response as? HTTPURLResponse)?.statusCode == 200 ? Self.parse($0) : nil }
            DispatchQueue.main.async { completion(articles) }
        }
        task = t
        t.resume()
    }

    func cancel() {
        task?.cancel()
        task = nil
    }

    static func parse(_ data: Data) -> [Article]? {
        struct Response: Decodable {
            struct Query: Decodable { let pages: [Page]? }
            struct Page: Decodable {
                struct Thumb: Decodable { let source: String }
                let title: String
                let index: Int?
                let extract: String?
                let description: String?
                let thumbnail: Thumb?
            }
            let query: Query?
        }
        guard let r = try? JSONDecoder().decode(Response.self, from: data) else { return nil }
        let pages = (r.query?.pages ?? []).sorted { ($0.index ?? .max) < ($1.index ?? .max) }
        return pages.compactMap { p in
            let slug = p.title.replacingOccurrences(of: " ", with: "_")
            guard let path = slug.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
                  let url = URL(string: "https://\(language).wikipedia.org/wiki/" + path) else { return nil }
            return Article(title: p.title, description: p.description ?? "",
                           extract: (p.extract ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                           url: url, thumbnail: p.thumbnail?.source)
        }
    }
}
