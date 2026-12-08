import Foundation
import Testing
@testable import MiyuCore

@Suite struct RankerTests {
    func item(_ title: String, _ kind: ItemKind = .app, aliases: [String] = []) -> Item {
        Item(id: title, title: title, subtitle: "", kind: kind, aliases: aliases,
             icon: .orb(symbol: "x", color: .blue), action: .copy(title))
    }

    func freshFrecency() -> Frecency {
        let d = UserDefaults(suiteName: "MiyuCoreTests-\(UUID().uuidString)")!
        return Frecency(defaults: d)
    }

    @Test func aliasesFindItemsAndRankBelowTitles() {
        let calc = item("Calculator", aliases: ["Calculadora"])
        let cal = item("Calendar", aliases: ["Calendario"])
        let index = SearchIndex(items: [cal, calc])
        let r = Ranker()
        #expect(r.rank(Query("calculadora"), in: index, frecency: freshFrecency()).first === calc)
        #expect(r.rank(Query("calend"), in: index, frecency: freshFrecency()).first === cal)
    }

    @Test func duplicateAliasesAreDropped() {
        let i = item("Safari", aliases: ["safari", "Safari", "Navegador"])
        #expect(i.searchTexts == ["Safari", "Navegador"])
    }

    @Test func appsWinTiesAgainstCommands() {
        let cmd = item("Notes", .command)
        let app = item("Notes", .app)
        let index = SearchIndex(items: [cmd, app])
        #expect(Ranker().rank(Query("notes"), in: index, frecency: freshFrecency()).first === app)
    }

    @Test func learnsWhatYouPick() {
        let chrome = item("Chrome"), calendar = item("Calendar")
        let index = SearchIndex(items: [calendar, chrome])
        let f = freshFrecency()
        let r = Ranker()
        let before = r.rank(Query("c"), in: index, frecency: f).first
        let other = before === chrome ? calendar : chrome
        for _ in 0..<3 { f.record(id: other.id, query: "c") }
        #expect(r.rank(Query("c"), in: index, frecency: f).first === other)
        #expect(r.recents(1, in: index, frecency: f).first === other)
    }

    @Test func highlightsCharactersOfTheTitle() {
        let settings = item("System Settings")
        let index = SearchIndex(items: [settings])
        let r = Ranker()
        #expect(r.highlight(Query("sys set"), settings, in: index) == [0, 1, 2, 7, 8, 9])
        // Items outside the index (files, calculations) are highlighted too.
        #expect(r.highlight(Query("mu"), item("Música"), in: index) == [0, 1])
        #expect(r.highlight(Query(""), settings, in: index).isEmpty)
    }
}
