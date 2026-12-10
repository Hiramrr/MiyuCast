import CryptoKit
import Foundation

/// Thumbnails of web results (Google Images, Wikipedia), saved to Caches so `IconCache` and the
/// preview read them like any local image. Old ones are deleted as new searches come in.
enum WebThumbs {
    static let directory: URL = {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return caches.appendingPathComponent("MiyuCast/WebThumbs", isDirectory: true)
    }()

    static let session: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 8
        cfg.httpAdditionalHeaders = ["User-Agent": "MiyuCast/1.0 (macOS launcher)"]
        cfg.urlCache = nil
        return URLSession(configuration: cfg)
    }()

    /// Where the picture for `source` (a URL or a data: URI) is kept.
    static func path(for source: String) -> String {
        let digest = Insecure.SHA1.hash(data: Data(source.utf8)).map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent(digest + ".img").path
    }

    /// Saves every picture in `sources` (https URLs or base64 data: URIs) and calls back on the
    /// main thread with the local paths, nil where one couldn't be fetched.
    static func fetch(_ sources: [String], completion: @escaping ([String?]) -> Void) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var paths = [String?](repeating: nil, count: sources.count)
        let group = DispatchGroup()
        let lock = NSLock()
        for (i, src) in sources.enumerated() {
            let dest = path(for: src)
            if FileManager.default.fileExists(atPath: dest) { lock.withLock { paths[i] = dest }; continue }
            if src.hasPrefix("data:") {
                if let comma = src.firstIndex(of: ","), let data = Data(base64Encoded: String(src[src.index(after: comma)...])),
                   (try? data.write(to: URL(fileURLWithPath: dest))) != nil {
                    lock.withLock { paths[i] = dest }
                }
                continue
            }
            guard let url = URL(string: src.hasPrefix("//") ? "https:" + src : src) else { continue }
            group.enter()
            session.dataTask(with: url) { data, response, _ in
                defer { group.leave() }
                guard let data, (response as? HTTPURLResponse)?.statusCode == 200,
                      (try? data.write(to: URL(fileURLWithPath: dest))) != nil else { return }
                lock.withLock { paths[i] = dest }
            }.resume()
        }
        group.notify(queue: .main) { completion(paths) }
    }

    /// Deletes thumbnails older than an hour (the results they belonged to are long gone).
    static func purgeOld() {
        WorkQueues.maintenance.async {
            let fm = FileManager.default
            guard let files = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey]) else { return }
            let cutoff = Date().addingTimeInterval(-3600)
            for f in files {
                let date = (try? f.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
                if date < cutoff { try? fm.removeItem(at: f) }
            }
        }
    }
}
