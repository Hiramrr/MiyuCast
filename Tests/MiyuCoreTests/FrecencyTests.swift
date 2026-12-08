import Foundation
import Testing
@testable import MiyuCore

@Suite struct FrecencyTests {
    let suite = "MiyuCoreTests-\(UUID().uuidString)"
    var defaults: UserDefaults { UserDefaults(suiteName: suite)! }

    func file(_ name: String) -> RememberedItem {
        RememberedItem(id: "/tmp/\(name)", title: name, subtitle: "/tmp", kind: .file, target: "/tmp/\(name)")
    }

    @Test func remembersMostUsedFirst() {
        let f = Frecency(defaults: defaults)
        for name in ["a.pdf", "b.pdf"] { f.record(id: "/tmp/\(name)", query: ""); f.remember(file(name)) }
        for _ in 0..<5 { f.record(id: "/tmp/b.pdf", query: "b") }
        #expect(f.rememberedItems.map(\.title) == ["b.pdf", "a.pdf"])
    }

    @Test func survivesRestart() {
        let f = Frecency(defaults: defaults)
        let web = RememberedItem(id: "web:tarea", title: "Buscar «Tarea» en Google", subtitle: "Web", kind: .web,
                                 target: "https://www.google.com/search?q=Tarea", query: "Tarea")
        f.record(id: web.id, query: "tar")
        f.remember(web)
        f.saveIfNeeded()
        let again = Frecency(defaults: defaults)
        #expect(again.rememberedItems == [web])
        #expect(again.boost(web.id) > 0)
        #expect(again.learnedBoost("tar", web.id) > 0)
    }

    @Test func forgetDropsItemAndHistory() {
        let f = Frecency(defaults: defaults)
        f.record(id: "/tmp/x.pdf", query: "")
        f.remember(file("x.pdf"))
        f.forget("/tmp/x.pdf")
        #expect(f.rememberedItems.isEmpty)
        #expect(f.boost("/tmp/x.pdf") == 0)
        #expect(!f.recordedIDs.contains("/tmp/x.pdf"))
    }

    @Test func rememberedItemsRankWithFrecency() {
        // Once a remembered file is in the index, using it makes it win over a fresher match.
        let f = Frecency(defaults: defaults)
        let notes = Item(id: "/tmp/notas.md", title: "notas.md", subtitle: "/tmp", kind: .file,
                         icon: .file("/tmp/notas.md"), action: .open(URL(fileURLWithPath: "/tmp/notas.md")))
        let app = Item(id: "Notes", title: "Notes", subtitle: "", kind: .app, icon: .file("/x"), action: .copy(""))
        let index = SearchIndex(items: [app, notes])
        let r = Ranker()
        #expect(r.rank(Query("no"), in: index, frecency: f).first === app)
        for _ in 0..<3 { f.record(id: notes.id, query: "no") }
        #expect(r.rank(Query("no"), in: index, frecency: f).first === notes)
        #expect(r.recents(1, in: index, frecency: f).first === notes)
    }

    @Test func calculationsAreNotRemembered() {
        #expect(!ItemKind.calc.remembers)
        #expect(ItemKind.web.remembers && ItemKind.url.remembers && ItemKind.file.remembers)
    }
}

@Suite struct ForgetTests {
    let defaults = UserDefaults(suiteName: "MiyuCoreTests-\(UUID().uuidString)")!

    @Test func forgetRemovesLearnedPicksToo() {
        let f = Frecency(defaults: defaults)
        for _ in 0..<3 { f.record(id: "chrome", query: "c") }
        f.record(id: "calendar", query: "c")
        #expect(f.learnedBoost("c", "chrome") > 0 && f.hasHistory("chrome"))
        f.forget("chrome")
        #expect(f.learnedBoost("c", "chrome") == 0)
        #expect(f.boost("chrome") == 0 && !f.hasHistory("chrome"))
        #expect(f.learnedBoost("c", "calendar") > 0)   // others keep theirs
        #expect(f.top(5) == ["calendar"])
    }

    @Test func forgetIsPersisted() {
        let f = Frecency(defaults: defaults)
        f.record(id: "x", query: "x")
        f.saveIfNeeded()
        f.forget("x")
        f.saveIfNeeded()
        #expect(!Frecency(defaults: defaults).hasHistory("x"))
    }

    @Test func forgetAllClearsEverything() {
        let f = Frecency(defaults: defaults)
        f.record(id: "a", query: "a")
        f.remember(RememberedItem(id: "a", title: "a", subtitle: "", kind: .url, target: "https://a.com"))
        f.forgetAll()
        #expect(f.top(5).isEmpty && f.rememberedItems.isEmpty && f.learnedBoost("a", "a") == 0)
    }
}
