import Foundation
import Testing
@testable import MiyuCore

@Suite struct MatchTierTests {
    func item(_ title: String, _ kind: ItemKind = .app, aliases: [String] = []) -> Item {
        Item(id: title, title: title, subtitle: "", kind: kind, aliases: aliases,
             icon: .orb(symbol: "x", color: .blue), action: .copy(title))
    }

    func tier(_ query: String, _ i: Item) -> MatchTier { MatchTier.of(i, typed: Query(query)) }

    @Test func fileNamedLikeTheQueryIsExact() {
        #expect(tier("sus", item("sus.jpg", .file)) == .exact)
        #expect(tier("coco", item("Coco.md", .file)) == .exact)
        #expect(tier("musica", item("Música")) == .exact)
    }

    @Test func wordStartsAndInitials() {
        #expect(tier("sus", item("Suspender", .command)) == .wordStart)
        #expect(tier("vsc", item("Visual Studio Code")) == .wordStart)
        #expect(tier("edit", item("TextEdit")) == .wordStart)
        #expect(tier("cal", item("Calendar", aliases: ["Calendario"])) == .wordStart)
    }

    @Test func substringAndScattered() {
        #expect(tier("coco", item("Notas de cacao y cocos.txt", .file)) == .wordStart)
        #expect(tier("oco", item("Coco.md", .file)) == .substring)
        #expect(tier("coco", item("Contacts", aliases: ["Contactos"])) == .scattered)
        #expect(tier("coco", item("Audio MIDI Setup", aliases: ["Configuración de Audio MIDI"])) == .scattered)
    }

    @Test func everyTypedWordCounts() {
        #expect(tier("vis code", item("Visual Studio Code")) == .wordStart)
        #expect(tier("vis ode", item("Visual Studio Code")) == .substring)
    }
}
