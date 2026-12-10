import Testing
@testable import MiyuCore

@Suite struct FuzzyTests {
    let m = FuzzyMatcher()

    func score(_ q: String, _ s: String) -> Float { m.score(Query(q), SearchKey(s)) }

    @Test func foldsAccentsAndKeepsASCII() {
        #expect(Fuzzy.fold("Música") == "Musica")
        #expect(Fuzzy.fold("Año Canción") == "Ano Cancion")
        #expect(Fuzzy.fold("ÀÁÂÃÄÅÇÈÉÊËÌÍÎÏÑÒÓÔÕÖÙÚÛÜÝàáâãäåçèéêëìíîïñòóôõöùúûüýÿ")
                == "AAAAAACEEEEIIIINOOOOOUUUUYaaaaaaceeeeiiiinooooouuuuyy")
        #expect(Fuzzy.fold("ＡＢＣ") == "ABC")
        #expect(Fuzzy.fold("Straße") == "Straße")
        let ascii = "Visual Studio Code"
        #expect(Fuzzy.fold(ascii) == ascii)
    }

    @Test func rejectsNonMatches() {
        #expect(score("xqz", "Safari") == -.infinity)
        #expect(score("fs", "Safari") == -.infinity)   // order matters
        #expect(score("safarix", "Safari") == -.infinity)
    }

    @Test func emptyQueryMatchesEverything() {
        #expect(score("", "Safari") == 0)
        #expect(score("", "") == 0)
        #expect(score("a", "") == -.infinity)
        var idx = KeyIndex()
        idx.append("", group: 0)
        #expect(idx.score(Query("a"), key: 0, using: m) == -.infinity)
        #expect(idx.positions(Query("a"), key: 0, using: m).isEmpty)
    }

    @Test func accentInsensitiveBothWays() {
        #expect(score("musica", "Música") > -.infinity)
        #expect(score("música", "Musica") > -.infinity)
    }

    @Test func exactBeatsPrefixBeatsScattered() {
        #expect(score("notes", "Notes") > score("notes", "Notes Helper"))
        #expect(score("notes", "Notes Helper") > score("notes", "Nice Old Tree Essays"))
    }

    @Test func wordStartsWin() {
        // v-s-c on word starts beats the same letters inside words.
        #expect(score("vsc", "Visual Studio Code") > score("vsc", "obvious scan"))
        #expect(score("ss", "System Settings") > score("ss", "Kiss"))
    }

    @Test func tokensMatchInAnyOrder() {
        #expect(score("set sys", "System Settings") > -.infinity)
        #expect(score("sys zzz", "System Settings") == -.infinity)
    }

    @Test func queryNormalization() {
        let q = Query("  \tMúsica   Clásica ")
        #expect(q.normalized == "musica   clasica")
        #expect(q.tokens.map { String(decoding: $0, as: UTF8.self) } == ["musica", "clasica"])
        #expect(Query("   ").isEmpty)
        #expect(Query("a b c d e f g h").tokens.count == Query.maxTokens)
    }

    @Test func positionsFollowTheBestAlignment() {
        let p = Set(m.positions(Query("sys set"), SearchKey("System Settings")))
        #expect(p == [0, 1, 2, 7, 8, 9])
        #expect(m.positions(Query("s"), SearchKey("System Settings")) == [0])
        #expect(m.positions(Query("safari"), SearchKey("Safari")) == [0, 1, 2, 3, 4, 5])
        #expect(m.positions(Query("abcd"), SearchKey("ab_abcd")) == [3, 4, 5, 6])
        #expect(m.positions(Query("zzz"), SearchKey("Safari")).isEmpty)
    }

    @Test func keyIndexScoresLikeSearchKey() {
        let names = ["Safari", "System Settings", "Música", "Visual Studio Code", "report_final 12.pdf", "a"]
        var index = KeyIndex()
        for (i, n) in names.enumerated() { index.append(n, group: i) }
        for q in ["s", "saf", "sys set", "musica", "vsc", "rep pdf", "zz"] {
            for (i, n) in names.enumerated() {
                #expect(index.score(Query(q), key: i, using: m) == score(q, n), "\(q) vs \(n)")
            }
        }
    }

    @Test func groupsKeepTheirBestKeyMinusPenalty() {
        var index = KeyIndex()
        index.append("Calculator", group: 0)
        index.append("Calculadora", group: 0, penalty: 0.15)
        index.append("Calendar", group: 1)
        var got: [Int: Float] = [:]
        index.forEachMatch(Query("calculadora"), using: m) { got[$0] = $1 }
        #expect(got.keys.sorted() == [0])
        #expect(got[0] == score("calculadora", "Calculadora") - 0.15)
        let (top, hits) = index.search(Query("cal"), limit: 1, using: m)
        #expect(hits == 2 && top.count == 1)
    }
}

@Suite struct TopKTests {
    @Test func keepsBestInOrder() {
        var t = TopK<String>(3)
        for (s, v) in [(1, "a"), (5, "b"), (3, "c"), (4, "d"), (2, "e")] { t.add(Float(s), v) }
        #expect(t.items.map(\.value) == ["b", "d", "c"])
    }

    @Test func tiesKeepInsertionOrder() {
        var t = TopK<Int>(5)
        for i in 0..<3 { t.add(1, i) }
        #expect(t.items.map(\.value) == [0, 1, 2])
    }

    @Test func zeroCapacityKeepsNothing() {
        var t = TopK<Int>(0)
        t.add(1, 1)
        #expect(t.items.isEmpty)
    }
}
