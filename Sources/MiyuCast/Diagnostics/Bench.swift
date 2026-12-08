import Foundation
import MiyuCore

/// `--bench`: how fast search is on this Mac's apps, plus a 200k file-name stress test.
enum Bench {
    static func time(_ iterations: Int, _ f: () -> Void) -> Double {
        let t0 = DispatchTime.now().uptimeNanoseconds
        for _ in 0..<iterations { f() }
        return Double(DispatchTime.now().uptimeNanoseconds - t0) / Double(iterations) / 1000
    }

    static func run() {
        let mem0 = Memory.footprintMB()
        let t0 = DispatchTime.now().uptimeNanoseconds
        let engine = SearchEngine()
        engine.rescanSync()
        print(String(format: "Índice: %d elementos (apps + comandos) en %.1f ms", engine.items.count, Diagnostics.ms(since: t0)))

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
        let names = CoreBench.syntheticNames(200_000)
        let tb = DispatchTime.now().uptimeNanoseconds
        var index = KeyIndex(reservingKeys: names.count, bytes: names.count * 24)
        for (i, n) in names.enumerated() { index.append(n, group: i) }
        let matcher = FuzzyMatcher()
        print(String(format: "\nEstrés: 200 000 nombres de archivo (índice en %.1f ms)", Diagnostics.ms(since: tb)))
        for q in ["rep fin", "fctr", "miyu", "zzzz", "proyecto pdf"] {
            let query = Query(q)
            var hits = 0
            let us = time(20) { hits = index.search(query, limit: 20, using: matcher).hits }
            print(String(format: "  %-13@ %7.2f ms  (%d coincidencias)", q as NSString, us / 1000, hits))
        }
        print(String(format: "\nMemoria (footprint): %.1f MB al inicio → %.1f MB con 200k claves cargadas", mem0, Memory.footprintMB()))
    }
}
