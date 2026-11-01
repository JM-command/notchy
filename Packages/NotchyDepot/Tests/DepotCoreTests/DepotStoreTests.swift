import XCTest
@testable import DepotCore

final class DepotStoreTests: XCTestCase {
    private var tmp: URL!
    private var clock: Date!

    override func setUpWithError() throws {
        tmp = FileManager.default.temporaryDirectory.appendingPathComponent("depot-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        clock = Date(timeIntervalSince1970: 1_800_000_000)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tmp)
    }

    private func makeStore() -> DepotStore {
        DepotStore(root: tmp.appendingPathComponent("Depot"), now: { [unowned self] in self.clock })
    }

    private func makeSource(_ name: String, _ content: String = "bonjour") throws -> URL {
        let url = tmp.appendingPathComponent("src-\(UUID().uuidString)").appendingPathComponent(name)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(content.utf8).write(to: url)
        return url
    }

    func testAddFileCopiesAndSurvivesOriginalDeletion() throws {
        let store = makeStore()
        let src = try makeSource("rapport.pdf", "12345")
        let item = try store.addFile(copying: src)
        try FileManager.default.removeItem(at: src)
        XCTAssertEqual(try String(contentsOf: store.fileURL(for: item)), "12345")
        XCTAssertEqual(item.size, 5)
        XCTAssertEqual(item.kind, .file)
        XCTAssertTrue(store.fileURL(for: item).path.contains(item.id.uuidString))
    }

    func testSameNameTwiceDoesNotCollide() throws {
        let store = makeStore()
        let a = try store.addFile(copying: try makeSource("photo.jpg", "a"))
        let b = try store.addFile(copying: try makeSource("photo.jpg", "bb"))
        XCTAssertNotEqual(store.fileURL(for: a), store.fileURL(for: b))
        XCTAssertEqual(try String(contentsOf: store.fileURL(for: a)), "a")
        XCTAssertEqual(try String(contentsOf: store.fileURL(for: b)), "bb")
        XCTAssertEqual(a.kind, .image)
    }

    func testTextBecomesTxtAndImageBecomesPng() throws {
        let store = makeStore()
        let t = try store.addText("Idée géniale pour demain\nsuite")
        XCTAssertEqual(t.fileName, "Idée géniale pour demain.txt")
        XCTAssertEqual(t.kind, .text)
        let i = try store.addImage(pngData: Data([1, 2, 3]))
        XCTAssertEqual(i.fileName, "Image.png")
        XCTAssertEqual(i.kind, .image)
        XCTAssertThrowsError(try store.addText("   \n"))
        XCTAssertThrowsError(try store.addImage(pngData: Data()))
    }

    func testMissingSourceThrows() {
        XCTAssertThrowsError(try makeStore().addFile(copying: tmp.appendingPathComponent("nope"))) {
            XCTAssertEqual($0 as? DepotError, .sourceMissing)
        }
    }

    func testFolderIsCopiedWithRecursiveSize() throws {
        let store = makeStore()
        let dir = tmp.appendingPathComponent("dossier")
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("sub"), withIntermediateDirectories: true)
        try Data("abc".utf8).write(to: dir.appendingPathComponent("a.txt"))
        try Data("defg".utf8).write(to: dir.appendingPathComponent("sub/b.txt"))
        let item = try store.addFile(copying: dir)
        XCTAssertEqual(item.size, 7)
    }

    func testPersistenceRoundTripKeepsOrder() throws {
        let store = makeStore()
        let first = try store.addText("premier")
        clock = clock.addingTimeInterval(60)
        let second = try store.addText("second")
        XCTAssertEqual(store.items.map(\.id), [second.id, first.id])
        let reloaded = makeStore()
        reloaded.load()
        XCTAssertEqual(reloaded.items, store.items)
    }

    func testCorruptedIndexStartsEmpty() throws {
        let store = makeStore()
        try FileManager.default.createDirectory(at: store.root, withIntermediateDirectories: true)
        try Data("pas du json".utf8).write(to: store.root.appendingPathComponent("depot.json"))
        store.load()
        XCTAssertTrue(store.items.isEmpty)
    }

    func testLoadDropsItemsWhoseFileDisappeared() throws {
        let store = makeStore()
        let kept = try store.addText("garde")
        let lost = try store.addText("perdu")
        try FileManager.default.removeItem(at: store.fileURL(for: lost))
        let reloaded = makeStore()
        reloaded.load()
        XCTAssertEqual(reloaded.items.map(\.id), [kept.id])
    }

    func testPurgeRemovesOnlyExpiredAndDeletesFiles() throws {
        let store = makeStore()
        let old = try store.addText("vieux")
        clock = clock.addingTimeInterval(6 * 86_400)
        let fresh = try store.addText("frais")
        clock = clock.addingTimeInterval(2 * 86_400)   // vieux = 8 j, frais = 2 j
        let removed = store.purge(retention: .sevenDays)
        XCTAssertEqual(removed.map(\.id), [old.id])
        XCTAssertEqual(store.items.map(\.id), [fresh.id])
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.folder(for: old).path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.fileURL(for: fresh).path))
    }

    func testPurgeNeverKeepsEverything() throws {
        let store = makeStore()
        _ = try store.addText("a")
        clock = clock.addingTimeInterval(400 * 86_400)
        XCTAssertTrue(store.purge(retention: .never).isEmpty)
        XCTAssertEqual(store.items.count, 1)
    }

    func testRemoveAndClear() throws {
        let store = makeStore()
        let a = try store.addText("a")
        _ = try store.addText("b")
        store.remove(a.id)
        XCTAssertEqual(store.items.count, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.folder(for: a).path))
        store.clear()
        XCTAssertTrue(store.items.isEmpty)
        let reloaded = makeStore()
        reloaded.load()
        XCTAssertTrue(reloaded.items.isEmpty)
    }

    func testRemovingOneItemLeavesOthersUntouched() throws {
        let store = makeStore()
        let a = try store.addText("a")
        let b = try store.addFile(copying: try makeSource("b.txt", "bb"))
        let c = try store.addText("c")
        store.remove(b.id)
        XCTAssertEqual(Set(store.items.map(\.id)), [a.id, c.id])
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.fileURL(for: a).path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.fileURL(for: c).path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.folder(for: b).path))
        let reloaded = makeStore()
        reloaded.load()
        XCTAssertEqual(Set(reloaded.items.map(\.id)), [a.id, c.id])
        store.remove(UUID())   // id inconnu : sans effet
        XCTAssertEqual(store.items.count, 2)
    }

    func testRemovingCopyNeverTouchesOriginal() throws {
        let store = makeStore()
        let src = try makeSource("original.txt", "x")
        let item = try store.addFile(copying: src)
        store.remove(item.id)
        XCTAssertTrue(FileManager.default.fileExists(atPath: src.path))
    }

    func testSizeLimitAndOrphans() throws {
        let store = makeStore()
        _ = try store.addText("abcdef")
        XCTAssertTrue(store.isOverLimit(5))
        XCTAssertFalse(store.isOverLimit(6))
        let orphan = store.root.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: orphan, withIntermediateDirectories: true)
        store.removeOrphans()
        XCTAssertFalse(FileManager.default.fileExists(atPath: orphan.path))
        XCTAssertEqual(store.items.count, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.fileURL(for: store.items[0]).path))
    }
}

final class DepotNamingTests: XCTestCase {
    func testSanitize() {
        XCTAssertEqual(DepotNaming.sanitize("a/b:c.txt"), "a-b-c.txt")
        XCTAssertEqual(DepotNaming.sanitize("  "), "Sans nom")
        XCTAssertEqual(DepotNaming.sanitize(".caché"), "caché")
        XCTAssertLessThanOrEqual(DepotNaming.sanitize(String(repeating: "x", count: 300) + ".pdf").count, 120)
    }

    func testUnique() {
        XCTAssertEqual(DepotNaming.unique("a.txt", existing: []), "a.txt")
        XCTAssertEqual(DepotNaming.unique("a.txt", existing: ["a.txt"]), "a 2.txt")
        XCTAssertEqual(DepotNaming.unique("A.txt", existing: ["a.txt", "A 2.txt"]), "A 3.txt")
        XCTAssertEqual(DepotNaming.unique("nom", existing: ["nom"]), "nom 2")
    }

    func testRetentionIntervals() {
        XCTAssertNil(DepotRetention.never.interval)
        XCTAssertEqual(DepotRetention.threeDays.interval, 3 * 86_400)
    }
}
