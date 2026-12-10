import AppKit
import os
import WebKit

/// "!imagen gatos": Google Images has no public API, so a hidden WebKit view loads the results
/// page like Safari would and reads the thumbnails, their titles and the pages they come from.
/// The view is made on the first search and let go after a while without searches (its web
/// process goes with it). Main thread only.
final class GoogleImageSearch: NSObject, WKNavigationDelegate {
    struct Image {
        let title: String
        let site: String
        let page: URL
        let thumbnail: String   // https URL or data: URI
    }

    enum Outcome {
        case images([Image])
        /// Google asked to prove this isn't a robot (`/sorry/`): `showVerification` lets the user do it.
        case blocked
        case failed
    }

    static let maxImages = 20
    private static let log = Logger(subsystem: "com.miyu.MiyuCast", category: "google-images")
    private static let idleRelease: TimeInterval = 120
    private static let pageTimeout: TimeInterval = 15
    private static let userAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

    /// The user passed Google's check in the window `showVerification` opened.
    var onVerified: (() -> Void)?
    private var webView: WKWebView?
    /// The load of the current search. Typing on cancels a load and starts another; WebKit still
    /// reports how the old one ended, and that must not end the new search.
    private var navigation: WKNavigation?
    private var completion: ((Outcome) -> Void)?
    private var generation = 0
    private var timeout: Timer?
    private var idleTimer: Timer?
    private var verifyWindow: NSWindow?
    private var lastURL: URL?

    func search(_ query: String, completion: @escaping (Outcome) -> Void) {
        cancel()
        var comps = URLComponents(string: "https://www.google.com/search")!
        comps.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "udm", value: "2"),   // the Images tab
            URLQueryItem(name: "hl", value: WikipediaSearch.language),
            URLQueryItem(name: "safe", value: "active"),
        ]
        guard let url = comps.url else { completion(.failed); return }
        generation += 1
        self.completion = completion
        lastURL = url
        let gen = generation
        timeout = Timer.scheduledTimer(withTimeInterval: Self.pageTimeout, repeats: false) { [weak self] _ in
            guard let self, self.generation == gen else { return }
            Self.log.error("timed out")
            self.finish(.failed)
        }
        idleTimer?.invalidate()
        navigation = view().load(URLRequest(url: url))
    }

    func cancel() {
        generation += 1
        completion = nil
        timeout?.invalidate()
        timeout = nil
        if verifyWindow == nil {
            navigation = nil
            webView?.stopLoading()
        }
        scheduleRelease()
    }

    /// Shows Google's "I'm not a robot" page in a small window. Once passed, the cookie stays in
    /// WebKit's store and the next searches work again.
    func showVerification() {
        let wv = view()
        if verifyWindow == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 640),
                             styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
            w.title = "Verificación de Google"
            w.isReleasedWhenClosed = false
            w.contentView = wv
            w.center()
            verifyWindow = w
            NotificationCenter.default.addObserver(self, selector: #selector(verifyWindowWillClose), name: NSWindow.willCloseNotification, object: w)
        }
        if wv.url?.path.hasPrefix("/sorry") != true, let lastURL { wv.load(URLRequest(url: lastURL)) }
        NSApp.activate(ignoringOtherApps: true)
        verifyWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func verifyWindowWillClose(_ note: Notification) {
        NotificationCenter.default.removeObserver(self, name: NSWindow.willCloseNotification, object: note.object)
        verifyWindow?.contentView = nil
        verifyWindow = nil
        scheduleRelease()
    }

    // MARK: - Web view

    private func view() -> WKWebView {
        if let webView { return webView }
        let cfg = WKWebViewConfiguration()
        cfg.mediaTypesRequiringUserActionForPlayback = .all
        // Tall, so the first rows of thumbnails count as on screen and load without scrolling.
        let wv = WKWebView(frame: NSRect(x: 0, y: 0, width: 1200, height: 2400), configuration: cfg)
        wv.customUserAgent = Self.userAgent
        wv.navigationDelegate = self
        webView = wv
        return wv
    }

    private func scheduleRelease() {
        idleTimer?.invalidate()
        idleTimer = Timer.scheduledTimer(withTimeInterval: Self.idleRelease, repeats: false) { [weak self] _ in
            guard let self, self.completion == nil, self.verifyWindow == nil else { return }
            self.webView?.stopLoading()
            self.webView?.navigationDelegate = nil
            self.webView = nil
        }
        idleTimer?.tolerance = 10
    }

    private func finish(_ outcome: Outcome) {
        Self.log.info("finish: \(String(describing: outcome).prefix(60), privacy: .public)")
        timeout?.invalidate()
        timeout = nil
        let done = completion
        completion = nil
        scheduleRelease()
        done?(outcome)
    }

    /// Whether WebKit is telling about the current search's load (any load counts while the
    /// verification window is open: the user is clicking through Google's pages there).
    private func isCurrent(_ nav: WKNavigation?) -> Bool { verifyWindow != nil || (nav != nil && nav === navigation) }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        Self.log.info("loaded \(webView.url?.path ?? "", privacy: .public)")
        guard isCurrent(navigation) else { return }
        if webView.url?.path.hasPrefix("/sorry") == true {
            if verifyWindow == nil { finish(.blocked) }
            return
        }
        // Passed the check: back to the hidden view, and to the search that was asked.
        if let w = verifyWindow {
            w.close()
            onVerified?()
        }
        guard completion != nil else { return }
        read(attempt: 0, gen: generation)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        Self.log.error("didFail: \(error.localizedDescription, privacy: .public)")
        if isCurrent(navigation), (error as NSError).code != NSURLErrorCancelled, verifyWindow == nil { finish(.failed) }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        Self.log.error("didFailProvisional: \(error.localizedDescription, privacy: .public)")
        if isCurrent(navigation), (error as NSError).code != NSURLErrorCancelled, verifyWindow == nil { finish(.failed) }
    }

    // MARK: - Reading the page

    /// Each result is a box with `data-lpage` (the page the picture is on) holding the
    /// thumbnail and two lines of text: the page's title and the site.
    private static let script = """
    (() => {
      const out = [];
      for (const box of document.querySelectorAll('[data-lpage]')) {
        let best = null, area = 0;
        for (const img of box.querySelectorAll('img')) {
          const r = img.getBoundingClientRect();
          if (r.width * r.height > area) { area = r.width * r.height; best = img; }
        }
        if (!best || area < 3600) continue;
        const src = best.currentSrc || best.src || '';
        const ok = src.startsWith('https://') || (src.startsWith('data:image/') && src.length > 400);
        const lines = (box.innerText || '').split('\\n').map(s => s.trim()).filter(Boolean);
        out.push({src: ok ? src : '', page: box.getAttribute('data-lpage') || '',
                  title: lines[0] || best.alt || '', site: lines.length > 1 ? lines[lines.length - 1] : ''});
        if (out.length >= 40) break;
      }
      return JSON.stringify(out);
    })()
    """

    /// Thumbnails further down load a moment after the page; tries again a couple of times
    /// while too few have a picture yet.
    private func read(attempt: Int, gen: Int) {
        let delay = attempt == 0 ? 0.35 : 0.5
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.generation == gen, let wv = self.webView else { return }
            wv.evaluateJavaScript(Self.script) { [weak self] result, _ in
                guard let self, self.generation == gen else { return }
                let images = (result as? String).map(Self.parse) ?? []
                Self.log.info("read attempt \(attempt): \(images.count) images, raw \((result as? String)?.count ?? -1)")
                if images.count < 12, attempt < 3 {
                    wv.evaluateJavaScript("window.scrollBy(0, 1200)")
                    self.read(attempt: attempt + 1, gen: gen)
                    return
                }
                self.finish(images.isEmpty ? .failed : .images(Array(images.prefix(Self.maxImages))))
            }
        }
    }

    static func parse(_ json: String) -> [Image] {
        struct Raw: Decodable { let src: String; let page: String; let title: String; let site: String }
        guard let raws = try? JSONDecoder().decode([Raw].self, from: Data(json.utf8)) else { return [] }
        return raws.compactMap { r in
            guard !r.src.isEmpty, let page = URL(string: r.page), page.scheme?.hasPrefix("http") == true else { return nil }
            return Image(title: r.title, site: r.site.isEmpty ? (page.host ?? "") : r.site, page: page, thumbnail: r.src)
        }
    }
}
