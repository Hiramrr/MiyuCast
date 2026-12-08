import CMiyuCore
import Foundation
import MiyuCore

/// `--bench-core`: runs the same workload on the Swift core (MiyuCore) and the Rust core
/// (core-rs, through its C API) in one process, on the same data, and checks that both
/// return exactly the same results.
enum CoreBench {
    static var sink: Double = 0   // keeps the optimizer from deleting the work

    /// Best mean (µs per iteration) over `rounds` rounds.
    static func measure(rounds: Int = 5, _ iterations: Int, _ f: () -> Void) -> Double {
        var best = Double.infinity
        for _ in 0..<rounds {
            let t0 = DispatchTime.now().uptimeNanoseconds
            for _ in 0..<iterations { f() }
            best = min(best, Double(DispatchTime.now().uptimeNanoseconds - t0) / Double(iterations) / 1000)
        }
        return best
    }

    // MARK: - Rust handles

    static func withUTF8<R>(_ s: String, _ f: (UnsafePointer<UInt8>?, Int) -> R) -> R {
        var s = s
        return s.withUTF8 { f($0.baseAddress, $0.count) }
    }

    final class RQuery {
        let ptr: OpaquePointer
        init(_ s: String) { ptr = CoreBench.withUTF8(s) { miyu_query_new($0, $1) } }
        deinit { miyu_query_free(ptr) }
    }

    final class RIndex {
        let ptr: OpaquePointer
        init(keys: Int, bytes: Int) { ptr = miyu_index_new(keys, bytes) }
        deinit { miyu_index_free(ptr) }
        func append(_ s: String, group: Int, penalty: Float = 0) {
            CoreBench.withUTF8(s) { miyu_index_push(ptr, $0, $1, UInt32(group), penalty) }
        }
    }

    /// Deterministic generator (xorshift64), the same one as core-rs.
    struct XorShift {
        var x: UInt64 = 0x9E37_79B9_7F4A_7C15
        mutating func next() -> UInt64 { x ^= x << 13; x ^= x >> 7; x ^= x << 17; return x }
    }

    static func syntheticNames(_ n: Int) -> [String] {
        let words = ["report", "final", "invoice", "photo", "project", "budget", "notes", "draft", "music", "video",
                     "tarea", "examen", "proyecto", "factura", "resumen", "MiyuCast", "readme", "config", "backup", "design",
                     "Música", "Fotografía", "Canción", "Año", "Presentación"]
        let exts = ["pdf", "docx", "png", "swift", "md", "xlsx", "mp3", "txt"]
        var rng = XorShift()
        return (0..<n).map { i in
            let a = words[Int(rng.next() % UInt64(words.count))]
            let b = words[Int(rng.next() % UInt64(words.count))]
            return "\(a)_\(b) \(i % 997).\(exts[i % exts.count])"
        }
    }

    // MARK: - Output

    static func row(_ label: String, _ swift: Double, _ rust: Double, unit: String = "µs") {
        let ratio = swift / rust
        let verdict = ratio >= 1 ? String(format: "Rust %.2f× más rápido", ratio) : String(format: "Swift %.2f× más rápido", 1 / ratio)
        let fmt: (Double) -> String = { unit == "ms" ? String(format: "%8.2f ms", $0 / 1000) : String(format: "%8.2f µs", $0) }
        print("  \(label.padding(toLength: 22, withPad: " ", startingAt: 0)) Swift \(fmt(swift))   Rust \(fmt(rust))   \(verdict)")
    }

    static var mismatches = 0
    static func check(_ ok: Bool, _ what: @autoclosure () -> String) {
        if !ok { mismatches += 1; if mismatches <= 10 { print("  ✗ DIFERENCIA: \(what())") } }
    }

    // MARK: - Run

    static func run() {
        let matcher = FuzzyMatcher()
        let rm = miyu_matcher_new()!
        defer { miyu_matcher_free(rm) }
        benchApps(matcher, rm)
        benchStress(matcher, rm)
        benchCalculator()
        print(mismatches == 0 ? "\n✓ Resultados idénticos en Swift y Rust" : "\n✗ \(mismatches) diferencias entre Swift y Rust")
        if sink == .pi { print("") }
    }

    /// The real catalog of this Mac: apps + commands + settings, with aliases.
    private static func benchApps(_ matcher: FuzzyMatcher, _ rm: OpaquePointer) {
        let engine = SearchEngine()
        engine.rescanSync()
        let items = engine.items
        var swiftIdx = KeyIndex()
        let rustIdx = RIndex(keys: items.count * 2, bytes: items.count * 40)
        var titleKey: [Int] = []
        for (g, item) in items.enumerated() {
            for (k, text) in item.searchTexts.enumerated() {
                let penalty = k == 0 ? 0 : SearchIndex.aliasPenalty
                let pos = swiftIdx.append(text, group: g, penalty: penalty)
                rustIdx.append(text, group: g, penalty: penalty)
                if k == 0 { titleKey.append(pos) }
            }
        }
        print("Índice real: \(items.count) elementos, \(swiftIdx.count) claves (apps + comandos + ajustes)")

        var outG = [UInt32](repeating: 0, count: 64)
        var outS = [Float](repeating: 0, count: 64)
        func rustRank(_ q: RQuery, _ limit: Int) -> (hits: Int, count: Int) {
            var count = 0
            let hits = outG.withUnsafeMutableBufferPointer { g in
                outS.withUnsafeMutableBufferPointer { s in
                    miyu_index_search(rustIdx.ptr, rm, q.ptr, limit, g.baseAddress, s.baseAddress, &count)
                }
            }
            return (hits, count)
        }

        let appQueries = ["s", "saf", "vsc", "term", "ajus", "chr", "musica", "sys set", "cal", "xqz", "calculadora", "blue"]
        print("\nRanking en apps/comandos, Top‑30 (mejor media de 5×3000):")
        var totS = 0.0, totR = 0.0
        for text in appQueries {
            let q = Query(text), rq = RQuery(text)
            // Same hits, same order, same scores.
            let (top, hits) = swiftIdx.search(q, limit: 30, using: matcher)
            let r = rustRank(rq, 30)
            check(hits == r.hits && top.count == r.count, "\(text): aciertos Swift \(hits) vs Rust \(r.hits)")
            for (n, e) in top.prefix(r.count).enumerated() {
                check(e.group == Int(outG[n]) && abs(e.score - outS[n]) < 1e-4,
                      "\(text) #\(n): \(items[e.group].title) \(e.score) vs \(items[Int(outG[n])].title) \(outS[n])")
            }
            let s = measure(3000) { sink += Double(swiftIdx.search(q, limit: 30, using: matcher).hits) }
            let rr = measure(3000) { sink += Double(rustRank(rq, 30).hits) }
            totS += s; totR += rr
            row("“\(text)” (\(hits))", s, rr)
        }
        row("TOTAL por tecla", totS / Double(appQueries.count), totR / Double(appQueries.count))

        // Highlighting the 8 visible rows.
        do {
            let text = "sys set", q = Query(text), rq = RQuery(text)
            let visible = swiftIdx.search(q, limit: 8, using: matcher).top.map(\.group)
            var outP = [UInt32](repeating: 0, count: 256)
            func rustPositions(_ g: Int) -> Int {
                outP.withUnsafeMutableBufferPointer { miyu_index_positions(rustIdx.ptr, rm, rq.ptr, titleKey[g], $0.baseAddress, 256) }
            }
            for g in visible {
                let sw = swiftIdx.positions(q, key: titleKey[g], using: matcher)
                let n = rustPositions(g)
                check(Set(sw) == Set(outP.prefix(n).map(Int.init)), "posiciones de \(items[g].title)")
            }
            let s = measure(2000) { for g in visible { sink += Double(swiftIdx.positions(q, key: titleKey[g], using: matcher).count) } }
            let r = measure(2000) { for g in visible { sink += Double(rustPositions(g)) } }
            row("Resaltar 8 filas", s, r)
        }

        // Parsing the query (done on every keystroke).
        do {
            let texts = ["vsc", "Música clásica", "sys set", "ajustes del sistema"]
            let s = measure(20000) { for t in texts { sink += Double(Query(t).tokens.count) } }
            let r = measure(20000) { for t in texts { let q = withUTF8(t) { miyu_query_new($0, $1) }; miyu_query_free(q) } }
            row("Analizar 4 consultas", s, r)
        }
    }

    /// 200 000 synthetic file names (deterministic, some with accents).
    private static func benchStress(_ matcher: FuzzyMatcher, _ rm: OpaquePointer) {
        let names = syntheticNames(200_000)
        print("\nEstrés: 200 000 nombres de archivo sintéticos (deterministas, con acentos)")
        let m0 = Memory.footprintMB()
        var t0 = DispatchTime.now().uptimeNanoseconds
        var swiftIdx = KeyIndex(reservingKeys: names.count, bytes: names.count * 24)
        for (i, n) in names.enumerated() { swiftIdx.append(n, group: i) }
        let buildS = Double(DispatchTime.now().uptimeNanoseconds - t0) / 1000
        let m1 = Memory.footprintMB()
        t0 = DispatchTime.now().uptimeNanoseconds
        let rustIdx = RIndex(keys: names.count, bytes: names.count * 24)
        for (i, n) in names.enumerated() { rustIdx.append(n, group: i) }
        let buildR = Double(DispatchTime.now().uptimeNanoseconds - t0) / 1000
        let m2 = Memory.footprintMB()
        row("Construir 200k claves", buildS, buildR, unit: "ms")
        print(String(format: "  %@ Swift %8.1f MB   Rust %8.1f MB", "Memoria de las claves".padding(toLength: 22, withPad: " ", startingAt: 0), m1 - m0, m2 - m1))

        var outK = [UInt32](repeating: 0, count: 32)
        for text in ["rep fin", "fctr", "miyu", "zzzz", "proyecto pdf", "musica", "cancion mp3"] {
            let q = Query(text), rq = RQuery(text)
            var rCount = 0
            func rustScan() -> Int {
                outK.withUnsafeMutableBufferPointer { miyu_index_topk_keys(rustIdx.ptr, rm, rq.ptr, 20, $0.baseAddress, &rCount) }
            }
            let (top, hits) = swiftIdx.search(q, limit: 20, using: matcher)
            let rHits = rustScan()
            check(hits == rHits && top.map(\.group) == outK.prefix(rCount).map(Int.init), "\(text): aciertos \(hits) vs \(rHits); top distinto")
            for i in stride(from: 0, to: names.count, by: 7) {
                let a = swiftIdx.score(q, key: i, using: matcher), b = miyu_index_score(rustIdx.ptr, rm, rq.ptr, i)
                check(a == b || abs(a - b) < 1e-4, "\(text) clave \(i) «\(names[i])»: \(a) vs \(b)")
            }
            let s = measure(rounds: 3, 5) { sink += Double(swiftIdx.search(q, limit: 20, using: matcher).hits) }
            let r = measure(rounds: 3, 5) { sink += Double(rustScan()) }
            row("“\(text)” (\(hits))", s, r, unit: "ms")
        }
    }

    private static func benchCalculator() {
        print("\nCalculadora:")
        let exprs = ["12*(3+4)/2", "sqrt(2)", "2^10", "5!", "2pi", "3x4", "1,5*2", "2048", "hola", "1/0", "10^20",
                     "1/3", "sin(pi/2)+cos(0)", "ln(e)*log(1000)", "((1+2)*(3+4))^2 % 7", "-3--3", "abc(2)", "1.2.3+1"]
        var buf = [UInt8](repeating: 0, count: 64)
        for e in exprs {
            let a = Calculator.evaluate(e).map(Calculator.format)
            var v = 0.0
            var b: String? = nil
            if withUTF8(e, { miyu_calc_eval($0, $1, &v) }) {
                let n = buf.withUnsafeMutableBufferPointer { miyu_calc_format(v, $0.baseAddress, 64) }
                b = String(decoding: buf.prefix(n), as: UTF8.self)
            }
            check(a == b, "calc «\(e)»: Swift \(a ?? "nil") vs Rust \(b ?? "nil")")
        }
        let s = measure(2000) { for e in exprs { if let v = Calculator.evaluate(e) { sink += v.isFinite ? 1 : 0 } } }
        let r = measure(2000) { for e in exprs { var v = 0.0; if withUTF8(e, { miyu_calc_eval($0, $1, &v) }) { sink += 1 } } }
        row("\(exprs.count) expresiones", s, r)
    }
}
