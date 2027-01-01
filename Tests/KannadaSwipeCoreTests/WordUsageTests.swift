import XCTest
@testable import KannadaSwipeCore

/// The rules for the optional word count: what may be kept, from which fields, and what is shared.
final class WordUsageTests: XCTestCase {
    func testOnlyWholeKannadaWordsAreKept() {
        for word in ["ಮನೆ", "ಶುಭಾಶಯಗಳು", "ಹೋಗ್ತೀನಿ", "ಕನ್\u{200C}ನಡ"] {
            XCTAssertTrue(WordUsage.isCollectable(word), word)
        }
        for word in ["", "hello", "ಮನೆ1", "ಮನೆa", "ok", "2027", "ಮನೆ೧", "೧೨೩", "ಮನೆ,", "ಮನೆ ಬಾ", "ಮನೆ😀", "\u{0CCD}", "user@mail.com"] {
            XCTAssertFalse(WordUsage.isCollectable(word), word)
        }
    }

    func testSensitiveFieldsAreSkipped() {
        // UIKeyboardType raw values: 0 default, 1 ASCII, 9 Twitter are fine.
        for type in [0, 1, 9] {
            XCTAssertTrue(WordUsage.allowsCollection(keyboardType: type, contentType: nil), "keyboard \(type)")
        }
        // Numbers and punctuation, URL, number pad, phone pad, name and phone, email, decimal
        // pad, web search, ASCII number pad.
        for type in [2, 3, 4, 5, 6, 7, 8, 10, 11] {
            XCTAssertFalse(WordUsage.allowsCollection(keyboardType: type, contentType: nil), "keyboard \(type)")
        }
        // UITextContentType raw values, as iOS reports them.
        for type in ["url", "email", "tel", "one-time-code", "username", "password", "new-password", "cc-number", "cc-csc"] {
            XCTAssertFalse(WordUsage.allowsCollection(keyboardType: 0, contentType: type), type)
        }
        for type in ["name", "location", "nickname"] {
            XCTAssertTrue(WordUsage.allowsCollection(keyboardType: 0, contentType: type), type)
        }
    }

    func testOnlyWordsUsedThreeTimesAreShared() {
        let counts = ["ಮನೆ": 5, "ಬಾ": 3, "ನಾಳೆ": 2, "ಸರಿ": 1, "hello": 9, "ಮನೆ1": 7]
        XCTAssertEqual(WordUsage.minimumToShare, 3)
        XCTAssertEqual(WordUsage.export(counts), "ಮನೆ\t5\nಬಾ\t3\n")
        XCTAssertEqual(WordUsage.export([:]), "")
    }

    func testStoreAddsRemovesAndClears() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString).appendingPathComponent("word-usage.tsv")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = WordUsageStore(url: url)
        XCTAssertEqual(store.load(), [:])
        store.add(["ಮನೆ": 2, "hello": 4, "ಬಾ": 1, "ನಾಳೆ": 0])
        store.add(["ಮನೆ": 1])
        XCTAssertEqual(store.load(), ["ಮನೆ": 3, "ಬಾ": 1])
        // The file holds only words and counts.
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "ಬಾ\t1\nಮನೆ\t3\n")
        store.remove(["ಬಾ"])
        XCTAssertEqual(store.load(), ["ಮನೆ": 3])
        store.clear()
        XCTAssertEqual(store.load(), [:])
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }
}
