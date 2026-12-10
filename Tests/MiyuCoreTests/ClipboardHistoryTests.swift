import Foundation
import Testing
@testable import MiyuCore

@Suite struct ClipboardHistoryTests {
    @Test func recordsTextAndImagesNewestFirst() {
        let h = ClipboardHistory()
        let t0 = Date(timeIntervalSince1970: 1000)
        h.addText("hola mundo", hash: "h1", sourceApp: "Notes", now: t0)
        h.addImage(fileName: "a.png", width: 1920, height: 1080, byteCount: 4096, hash: "h2", sourceApp: "Safari", now: t0.addingTimeInterval(10))
        h.addText("https://apple.com", hash: "h3", sourceApp: "Safari", now: t0.addingTimeInterval(20))

        #expect(h.entries.count == 3)
        #expect(h.entries[0].textValue == "https://apple.com")
        #expect(h.entries[1].imageFileName == "a.png")
        #expect(h.entries[1].titlePreview == "Imagen 1920 × 1080")
        #expect(h.entries[2].textValue == "hola mundo")
    }

    @Test func ignoresEmptyAndWhitespaceText() {
        let h = ClipboardHistory()
        #expect(h.addText("", hash: "e1").entry == nil)
        #expect(h.addText("   \n\t  ", hash: "e2").entry == nil)
        #expect(h.entries.isEmpty)
    }

    @Test func deduplicatesTextAndImagesByHash() {
        let h = ClipboardHistory()
        let t0 = Date(timeIntervalSince1970: 2000)
        h.addText("primero", hash: "t1", now: t0)
        h.addImage(fileName: "orig.png", width: 800, height: 600, byteCount: 1000, hash: "img1", now: t0.addingTimeInterval(5))
        h.addText("segundo", hash: "t2", now: t0.addingTimeInterval(10))

        // Re-copying "primero" moves it to top without duplicating.
        h.addText("primero", hash: "t1", now: t0.addingTimeInterval(20))
        #expect(h.entries.count == 3)
        #expect(h.entries[0].textValue == "primero")

        // Re-copying the same image keeps orig.png and marks dup.png for eviction.
        let dup = h.addImage(fileName: "dup.png", width: 800, height: 600, byteCount: 1000, hash: "img1", now: t0.addingTimeInterval(30))
        #expect(h.entries.count == 3)
        #expect(h.entries[0].imageFileName == "orig.png")
        #expect(dup.evictedImages == ["dup.png"])
    }

    @Test func pinnedItemsStayAtTopAndSurviveClearAndPrune() {
        let h = ClipboardHistory(maxEntries: 2, maxImages: 1, maxImageBytes: 2000)
        let t0 = Date(timeIntervalSince1970: 3000)
        let img = h.addImage(fileName: "pinned.png", width: 100, height: 100, byteCount: 1500, hash: "p1", now: t0).entry
        h.togglePin(id: img.id)

        h.addText("uno", hash: "u1", now: t0.addingTimeInterval(10))
        let res = h.addImage(fileName: "extra.png", width: 100, height: 100, byteCount: 1500, hash: "p2", now: t0.addingTimeInterval(20))

        // Pinned image stays at index 0; unpinned older entry is evicted by caps.
        #expect(h.entries.first?.id == img.id)
        #expect(h.entries.first?.pinned == true)
        #expect(!res.evictedImages.contains("pinned.png"))

        let cleared = h.clear(keepPinned: true)
        #expect(h.entries.map(\.id) == [img.id])
        #expect(!cleared.contains("pinned.png"))
    }

    @Test func enforcesImageCountAndByteBudgets() {
        let h = ClipboardHistory(maxEntries: 10, maxImages: 2, maxImageBytes: 5000)
        let t0 = Date(timeIntervalSince1970: 4000)
        h.addImage(fileName: "1.png", width: 10, height: 10, byteCount: 2000, hash: "i1", now: t0)
        h.addImage(fileName: "2.png", width: 10, height: 10, byteCount: 2000, hash: "i2", now: t0.addingTimeInterval(1))
        let res = h.addImage(fileName: "3.png", width: 10, height: 10, byteCount: 2000, hash: "i3", now: t0.addingTimeInterval(2))

        // 3rd image pushes over maxImages=2 and maxImageBytes=5000 -> oldest ("1.png") is evicted.
        #expect(res.evictedImages == ["1.png"])
        #expect(h.entries.compactMap(\.imageFileName) == ["3.png", "2.png"])
    }

    @Test func searchesByTextSourceAppAndImageKeywords() {
        let h = ClipboardHistory()
        let t0 = Date(timeIntervalSince1970: 5000)
        h.addText("SELECT * FROM usuarios\nWHERE activo = 1", hash: "s1", sourceApp: "TablePlus", now: t0)
        h.addImage(fileName: "shot.png", width: 2560, height: 1440, byteCount: 80_000, hash: "s2", sourceApp: "Figma", now: t0.addingTimeInterval(5))
        h.addText("https://github.com/miyu", hash: "s3", sourceApp: "Safari", now: t0.addingTimeInterval(10))

        #expect(h.search(Query("")).count == 3)
        #expect(h.search(Query("imagen")).map(\.imageFileName) == ["shot.png"])
        #expect(h.search(Query("figma")).map(\.imageFileName) == ["shot.png"])
        #expect(h.search(Query("usuarios")).first?.sourceApp == "TablePlus")
        #expect(h.search(Query("enlace")).first?.textValue == "https://github.com/miyu")
    }

    @Test func persistsAndReloadsFromDisk() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("miyu-clip-\(UUID().uuidString)", isDirectory: true)
        let url = dir.appendingPathComponent("history.json")
        defer { try? FileManager.default.removeItem(at: dir) }

        let h = ClipboardHistory()
        let t0 = Date(timeIntervalSince1970: 6000)
        h.addText("nota guardada", hash: "k1", sourceApp: "Notes", now: t0)
        let img = h.addImage(fileName: "pic.png", width: 640, height: 480, byteCount: 1234, hash: "k2", sourceApp: "Preview", now: t0.addingTimeInterval(1)).entry
        h.togglePin(id: img.id)
        h.save(to: url)

        let reloaded = ClipboardHistory()
        reloaded.load(from: url)
        #expect(reloaded.entries == h.entries)
        #expect(reloaded.entries.first?.pinned == true)
    }

    @Test func removesEntriesWithMissingImages() {
        let h = ClipboardHistory()
        h.addImage(fileName: "exists.png", width: 10, height: 10, byteCount: 100, hash: "a")
        h.addImage(fileName: "gone.png", width: 10, height: 10, byteCount: 100, hash: "b")
        h.addText("texto", hash: "c")

        let dropped = h.removeMissingImages(existingFileNames: ["exists.png"])
        #expect(dropped == 1)
        #expect(h.entries.count == 2)
        #expect(h.entries.compactMap(\.imageFileName) == ["exists.png"])
    }

    @Test func clipboardKindsDoNotTeachFrecency() {
        #expect(!ItemKind.clipboardText.remembers)
        #expect(!ItemKind.clipboardImage.remembers)
    }

    @Test func singleLinePreviewCollapsesWhitespace() {
        let preview = ClipboardEntry.singleLinePreview("  hola\n\tmundo   bonito \n")
        #expect(preview == "hola mundo bonito")
    }
}
