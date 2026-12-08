import AppKit

enum Bench {
    static func time(_ iterations: Int, _ f: () -> Void) -> Double {
        let t0 = DispatchTime.now().uptimeNanoseconds
        for _ in 0..<iterations { f() }
        return Double(DispatchTime.now().uptimeNanoseconds - t0) / Double(iterations) / 1000
    }

    static func run() {
        let mem0 = memoryFootprintMB()
        let t0 = DispatchTime.now().uptimeNanoseconds
        let engine = SearchEngine()
        engine.rescanSync()
        let scanMs = Double(DispatchTime.now().uptimeNanoseconds - t0) / 1e6
        print(String(format: "Índice: %d elementos (apps + comandos) en %.1f ms", engine.items.count, scanMs))

        let queries = ["s", "saf", "vsc", "term", "ajus", "chr", "musica", "sys set", "cal", "xqz"]
        print("\nBúsqueda en apps/comandos (media de 2000 repeticiones):")
        for q in queries {
            let query = Query(q)
            var top: [Item] = []
            let us = time(2000) { top = engine.rank(query) }
            let names = top.prefix(3).map(\.title).joined(separator: ", ")
            print(String(format: "  %-9@ %7.2f µs  → %@", q as NSString, us, names as NSString))
        }

        // Stress test: 200k synthetic file names.
        let words = ["report", "final", "invoice", "photo", "project", "budget", "notes", "draft", "music", "video",
                     "tarea", "examen", "proyecto", "factura", "resumen", "MiyuCast", "readme", "config", "backup", "design"]
        let exts = ["pdf", "docx", "png", "swift", "md", "xlsx", "mp3", "txt"]
        var rng = SystemRandomNumberGenerator()
        let keys: [SearchKey] = (0..<200_000).map { i in
            let a = words.randomElement(using: &rng)!, b = words.randomElement(using: &rng)!
            return SearchKey("\(a)_\(b) \(i % 997).\(exts[i % exts.count])")
        }
        let matcher = FuzzyMatcher()
        print("\nEstrés: 200 000 nombres de archivo")
        for q in ["rep fin", "fctr", "miyu", "zzzz", "proyecto pdf"] {
            let query = Query(q)
            var hits = 0
            let us = time(20) {
                var top = TopK<Int>(20)
                hits = 0
                for (i, k) in keys.enumerated() {
                    let s = matcher.score(query, k)
                    if s > -.infinity { hits += 1; top.add(s, i) }
                }
            }
            print(String(format: "  %-13@ %7.2f ms  (%d coincidencias)", q as NSString, us / 1000, hits))
        }
        print(String(format: "\nMemoria (footprint): %.1f MB al inicio → %.1f MB con 200k claves cargadas", mem0, memoryFootprintMB()))
    }

    static func makeIconset(_ dir: String) {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        for s in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let img = IconCache.shared.render(size: CGFloat(s), scale: CGFloat(scale)) { _ in Aqua.drawAppIcon(size: CGFloat(s)) }
                guard let rep = img.representations.first as? NSBitmapImageRep,
                      let png = rep.representation(using: .png, properties: [:]) else { continue }
                let name = scale == 1 ? "icon_\(s)x\(s).png" : "icon_\(s)x\(s)@2x.png"
                try? png.write(to: URL(fileURLWithPath: dir + "/" + name))
            }
        }
    }
}
