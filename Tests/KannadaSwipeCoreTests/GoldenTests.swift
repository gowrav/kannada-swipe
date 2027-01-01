import XCTest
@testable import KannadaSwipeCore

/// Checks the Swift port against output recorded from the web prototype.
/// Regenerate the fixture with `node tools/make-golden.mjs`.
final class GoldenTests: XCTestCase {
    struct Golden: Decodable {
        struct Word: Decodable { let w: String; let f: Double; let sp: [String] }
        struct Match: Decodable { let s: String; let w: String; let plain: [String]; let afterHosa: [String] }
        let tiers: [[String]]
        let phrases: [String]
        let words: [Word]
        let next: [String: [String]]
        let toKn: [[String]]
        let typed: [TypedCase]
        let match: [Match]
    }

    struct TypedCase: Decodable {
        let latin: String
        let choices: [String]
        init(from decoder: Decoder) throws {
            var c = try decoder.unkeyedContainer()
            latin = try c.decode(String.self)
            choices = try c.decode([String].self)
        }
    }

    static let golden: Golden = {
        let url = Bundle.module.url(forResource: "golden", withExtension: "json", subdirectory: "Fixtures")!
        return try! JSONDecoder().decode(Golden.self, from: Data(contentsOf: url))
    }()

    let engine = SwipeEngine(vocabulary: .builtIn)
    var golden: Golden { Self.golden }

    func testWordListMatchesPrototype() {
        XCTAssertEqual(WordList.tiers.map { $0.words.split(whereSeparator: \.isWhitespace).map(String.init) }, golden.tiers)
        XCTAssertEqual(WordList.phrases, golden.phrases)
        XCTAssertEqual(engine.allWords, golden.words.map(\.w))
        XCTAssertEqual(engine.wordCount, 391)
        XCTAssertEqual(engine.spellingCount, 859)
    }

    func testSpellings() {
        for word in golden.words {
            XCTAssertEqual(engine.spellings(of: word.w), word.sp, word.w)
        }
        XCTAssertEqual(Transliteration.spellings(of: "ಶುಭಾಶಯಗಳು").first, "shubhashayagalu")
        XCTAssertTrue(Transliteration.spellings(of: "ಶುಭಾಶಯಗಳು").contains("subhasayagalu"))
    }

    func testNextWords() {
        for (word, next) in golden.next {
            XCTAssertEqual(engine.nextWords(after: word), next, word)
        }
        XCTAssertEqual(engine.nextWords(after: "ಯಾವುದೂ ಇಲ್ಲ"), [])
    }

    func testTappedLetters() {
        for pair in golden.toKn {
            XCTAssertEqual(Transliteration.toKannada(pair[0]), pair[1], pair[0])
        }
        for item in golden.typed {
            XCTAssertEqual(engine.typed(item.latin), item.choices, item.latin)
        }
        XCTAssertEqual(Transliteration.toKannada("gireesh"), "ಗಿರೀಶ್")
    }

    func testExactSwipes() {
        for item in golden.match {
            let path = KeyGrid.route(item.s)
            XCTAssertEqual(engine.match(path: path, previous: ""), item.plain, item.s)
            XCTAssertEqual(engine.match(path: path, previous: "ಹೊಸ"), item.afterHosa, item.s)
        }
    }

    func testLearning() {
        let engine = SwipeEngine(vocabulary: .builtIn)
        XCTAssertFalse(engine.allWords.contains("ಗಿರೀಶ್"))
        XCTAssertTrue(engine.learn(word: "ಗಿರೀಶ್", spelling: "girish"))
        XCTAssertFalse(engine.learn(word: "ಗಿರೀಶ್", spelling: "girish"))
        XCTAssertFalse(engine.learn(word: "hello", spelling: "hello"))
        XCTAssertEqual(engine.match(path: KeyGrid.route("girish")).first, "ಗಿರೀಶ್")
        XCTAssertEqual(engine.typed("girish").first, "ಗಿರೀಶ್")

        let restored = SwipeEngine(vocabulary: .builtIn, learned: [("ಗಿರೀಶ್", "girish")])
        XCTAssertEqual(restored.match(path: KeyGrid.route("girish")).first, "ಗಿರೀಶ್")
        XCTAssertEqual(restored.wordCount, 392)
    }

    func testOddPaths() {
        XCTAssertEqual(engine.match(path: []), [])
        let q = KeyGrid.center(of: "q")!
        _ = engine.match(path: [q])
        _ = engine.match(path: [q, q, q])
        XCTAssertEqual(engine.match(path: [SwipePoint(x: 40, y: 40), SwipePoint(x: 60, y: 60)]), [])
    }
}
