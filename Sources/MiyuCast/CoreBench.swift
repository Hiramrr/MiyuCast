import Foundation
import CMiyuCore

/// `MiyuCast --bench-core`: corre la misma carga en el núcleo Swift y en el núcleo Rust
/// (core-rs, vía FFI) dentro del mismo proceso, con los mismos datos, y comprueba que
/// ambos devuelvan exactamente los mismos resultados.
enum CoreBench {
    static var sink: Double = 0   // evita que el optimizador borre el trabajo

    /// Mejor media (µs por iteración) de `rounds` rondas.
    static func measure(rounds: Int = 5, _ iterations: Int, _ f: () -> Void) -> Double {
        var best = Double.infinity
        for _ in 0..<rounds {
            let t0 = DispatchTime.now().uptimeNanoseconds
            for _ in 0..<iterations { f() }
            let us = Double(DispatchTime.now().uptimeNanoseconds - t0) / Double(iterations) / 1000
            best = min(best, us)
        }
        return best
    }

    static func withUTF8<R>(_ s: String, _ f: (UnsafePointer<UInt8>?, Int) -> R) -> R {
        var s = s
        return s.withUTF8 { f($0.baseAddress, $0.count) }
    }

    final class RQuery {
        let ptr: OpaquePointer
        init(_ s: String) { ptr = CoreBench.withUTF8(s) { miyu_query_new($0, $1) } }
        deinit { miyu_query_free(ptr) }
    }

    /// Generador determinista (xorshift64), idéntico en `core-rs/src/bin/bench.rs`.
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

    static func run() {
        let matcher = FuzzyMatcher()
        let rm = miyu_matcher_new()!
        defer { miyu_matcher_free(rm) }

        // ───────────────────────── 1. Apps + comandos reales ─────────────────────────
        let engine = SearchEngine()
        engine.rescanSync()
        let items = engine.items
        // Los alias no se guardan como texto en Item, así que se toman de sus claves; ambos
        // núcleos indexan exactamente los mismos textos (título original + alias).
        let texts: [[String]] = items.map { item in
            [item.title] + item.keys.dropFirst().map { String(decoding: $0.bytes, as: UTF8.self) }
        }
        let swiftKeys: [[SearchKey]] = texts.map { $0.map(SearchKey.init) }
        let appIdx = miyu_index_new(items.count * 2, items.count * 40)!
        defer { miyu_index_free(appIdx) }
        var titleKey: [Int] = []
        var keyCount = 0
        for (g, ts) in texts.enumerated() {
            for (k, text) in ts.enumerated() {
                if k == 0 { titleKey.append(keyCount) }
                withUTF8(text) { miyu_index_push(appIdx, $0, $1, UInt32(g), k == 0 ? 0 : 0.15) }
                keyCount += 1
            }
        }
        print("Índice real: \(items.count) elementos, \(keyCount) claves (apps + comandos + ajustes)")

        func swiftRank(_ q: Query, _ limit: Int) -> (TopK<Int>, Int) {
            var top = TopK<Int>(limit)
            var hits = 0
            for (g, keys) in swiftKeys.enumerated() {
                var best = -Float.infinity
                for (k, key) in keys.enumerated() {
                    var s = matcher.score(q, key)
                    if s == -.infinity { continue }
                    if k > 0 { s -= 0.15 }
                    if s > best { best = s }
                }
                if best == -.infinity { continue }
                hits += 1
                top.add(best, g)
            }
            return (top, hits)
        }

        var outG = [UInt32](repeating: 0, count: 64)
        var outS = [Float](repeating: 0, count: 64)
        func rustRank(_ q: RQuery, _ limit: Int) -> (Int, Int) {
            var count = 0
            let hits = outG.withUnsafeMutableBufferPointer { g in
                outS.withUnsafeMutableBufferPointer { s in
                    miyu_index_search(appIdx, rm, q.ptr, limit, g.baseAddress, s.baseAddress, &count)
                }
            }
            return (hits, count)
        }

        let appQueries = ["s", "saf", "vsc", "term", "ajus", "chr", "musica", "sys set", "cal", "xqz", "calculadora", "blue"]
        print("\nRanking en apps/comandos, Top‑30 (mejor media de 5×3000):")
        var totS = 0.0, totR = 0.0
        for text in appQueries {
            let q = Query(text), rq = RQuery(text)
            // Verificación: mismos aciertos, mismo orden, mismas puntuaciones.
            let (st, sh) = swiftRank(q, 30)
            let (rh, rc) = rustRank(rq, 30)
            check(sh == rh && st.items.count == rc, "\(text): aciertos Swift \(sh) vs Rust \(rh)")
            for (n, e) in st.items.prefix(rc).enumerated() {
                check(abs(e.score - outS[n]) < 1e-4, "\(text) #\(n): \(items[e.value].title) \(e.score) vs \(items[Int(outG[n])].title) \(outS[n])")
            }
            let s = measure(3000) { sink += Double(swiftRank(q, 30).1) }
            let r = measure(3000) { sink += Double(rustRank(rq, 30).0) }
            totS += s; totR += r
            row("“\(text)” (\(sh))", s, r)
        }
        row("TOTAL por tecla", totS / Double(appQueries.count), totR / Double(appQueries.count))

        // Resaltado de las 8 filas visibles.
        do {
            let text = "sys set", q = Query(text), rq = RQuery(text)
            let (st, _) = swiftRank(q, 8)
            let visible = st.items.map(\.value)
            var outP = [UInt32](repeating: 0, count: 256)
            for g in visible {
                var sw = Set<Int>()
                for t in q.tokens { sw.formUnion(matcher.positions(t, swiftKeys[g][0])) }
                let n = outP.withUnsafeMutableBufferPointer { miyu_index_positions(appIdx, rm, rq.ptr, titleKey[g], $0.baseAddress, 256) }
                check(sw == Set(outP.prefix(n).map(Int.init)), "posiciones de \(items[g].title)")
            }
            let s = measure(2000) {
                for g in visible { for t in q.tokens { sink += Double(matcher.positions(t, swiftKeys[g][0]).count) } }
            }
            let r = measure(2000) {
                for g in visible { sink += Double(outP.withUnsafeMutableBufferPointer { miyu_index_positions(appIdx, rm, rq.ptr, titleKey[g], $0.baseAddress, 256) }) }
            }
            row("Resaltar 8 filas", s, r)
        }

        // Analizar la consulta (se hace en cada tecla).
        do {
            let texts = ["vsc", "Música clásica", "sys set", "ajustes del sistema"]
            let s = measure(20000) { for t in texts { sink += Double(Query(t).tokens.count) } }
            let r = measure(20000) { for t in texts { let q = withUTF8(t) { miyu_query_new($0, $1) }; miyu_query_free(q) } }
            row("Analizar 4 consultas", s, r)
        }

        // ───────────────────────── 2. Estrés: 200 000 nombres ─────────────────────────
        let names = syntheticNames(200_000)
        print("\nEstrés: 200 000 nombres de archivo sintéticos (deterministas, con acentos)")
        let m0 = memoryFootprintMB()
        var t0 = DispatchTime.now().uptimeNanoseconds
        let keys = names.map { SearchKey($0) }
        let buildS = Double(DispatchTime.now().uptimeNanoseconds - t0) / 1000
        let m1 = memoryFootprintMB()
        t0 = DispatchTime.now().uptimeNanoseconds
        let bigIdx = miyu_index_new(names.count, names.count * 24)!
        defer { miyu_index_free(bigIdx) }
        for (i, n) in names.enumerated() { withUTF8(n) { miyu_index_push(bigIdx, $0, $1, UInt32(i), 0) } }
        let buildR = Double(DispatchTime.now().uptimeNanoseconds - t0) / 1000
        let m2 = memoryFootprintMB()
        row("Construir 200k claves", buildS, buildR, unit: "ms")
        print(String(format: "  %@ Swift %8.1f MB   Rust %8.1f MB", "Memoria de las claves".padding(toLength: 22, withPad: " ", startingAt: 0), m1 - m0, m2 - m1))

        var outK = [UInt32](repeating: 0, count: 32)
        for text in ["rep fin", "fctr", "miyu", "zzzz", "proyecto pdf", "musica", "cancion mp3"] {
            let q = Query(text), rq = RQuery(text)
            var top = TopK<Int>(20)
            var hits = 0
            func swiftScan() {
                top = TopK<Int>(20); hits = 0
                for (i, k) in keys.enumerated() {
                    let s = matcher.score(q, k)
                    if s > -.infinity { hits += 1; top.add(s, i) }
                }
            }
            var rCount = 0, rHits = 0
            func rustScan() {
                rHits = outK.withUnsafeMutableBufferPointer { miyu_index_topk_keys(bigIdx, rm, rq.ptr, 20, $0.baseAddress, &rCount) }
            }
            swiftScan(); rustScan()
            check(hits == rHits && top.items.map(\.value) == outK.prefix(rCount).map(Int.init),
                  "\(text): aciertos \(hits) vs \(rHits); top distinto")
            // Comparación exhaustiva de puntuaciones en la primera pasada.
            for i in stride(from: 0, to: keys.count, by: 7) {
                let a = matcher.score(q, keys[i]), b = miyu_index_score(bigIdx, rm, rq.ptr, i)
                check(a == b || abs(a - b) < 1e-4, "\(text) clave \(i) «\(names[i])»: \(a) vs \(b)")
            }
            let s = measure(rounds: 3, 5) { swiftScan(); sink += Double(hits) }
            let r = measure(rounds: 3, 5) { rustScan(); sink += Double(rHits) }
            row("“\(text)” (\(hits))", s, r, unit: "ms")
        }

        // ───────────────────────── 3. Calculadora ─────────────────────────
        print("\nCalculadora:")
        let exprs = ["12*(3+4)/2", "sqrt(2)", "2^10", "5!", "2pi", "3x4", "1,5*2", "2048", "hola", "1/0", "10^20",
                     "1/3", "sin(pi/2)+cos(0)", "ln(e)*log(1000)", "((1+2)*(3+4))^2 % 7", "-3--3", "abc(2)", "1.2.3+1"]
        var buf = [UInt8](repeating: 0, count: 64)
        for e in exprs {
            let a = Calculator.evaluate(e).map(Calculator.format)
            var v = 0.0
            let ok = withUTF8(e) { miyu_calc_eval($0, $1, &v) }
            var b: String? = nil
            if ok { let n = buf.withUnsafeMutableBufferPointer { miyu_calc_format(v, $0.baseAddress, 64) }; b = String(decoding: buf.prefix(n), as: UTF8.self) }
            check(a == b, "calc «\(e)»: Swift \(a ?? "nil") vs Rust \(b ?? "nil")")
        }
        let s = measure(2000) { for e in exprs { if let v = Calculator.evaluate(e) { sink += v.isFinite ? 1 : 0 } } }
        let r = measure(2000) { for e in exprs { var v = 0.0; if withUTF8(e, { miyu_calc_eval($0, $1, &v) }) { sink += 1 } } }
        row("\(exprs.count) expresiones", s, r)

        print(mismatches == 0 ? "\n✓ Resultados idénticos en Swift y Rust" : "\n✗ \(mismatches) diferencias entre Swift y Rust")
        if sink == .pi { print("") }
    }
}
