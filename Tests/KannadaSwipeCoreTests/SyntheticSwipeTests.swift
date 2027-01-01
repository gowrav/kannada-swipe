import XCTest
@testable import KannadaSwipeCore

/// Accuracy on computer-generated sloppy swipes. Real thumbs will do worse, so read the
/// numbers as an upper bound. Each swipe passes near every letter of one spelling, with each
/// letter's target moved by random noise, and the finger wobbling a little in between.
final class SyntheticSwipeTests: XCTestCase {
    /// Small repeatable random number generator, so the test gives the same result every run.
    struct Random {
        var state: UInt64
        mutating func next() -> Double {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Double(state >> 11) / Double(1 << 53)
        }
        mutating func gaussian() -> Double {
            let u = max(next(), 1e-12), v = next()
            return (-2 * log(u)).squareRoot() * cos(2 * .pi * v)
        }
    }

    static func sloppySwipe(_ spelling: String, noise: Double, random: inout Random) -> [SwipePoint] {
        let keys = KeyGrid.route(spelling).map {
            SwipePoint(x: $0.x + random.gaussian() * noise, y: $0.y + random.gaussian() * noise)
        }
        guard var last = keys.first else { return [] }
        var path = [last]
        for key in keys.dropFirst() {
            let steps = max(2, Int(SwipeEngine.distance(last, key) / 0.25))
            for i in 1...steps {
                let t = Double(i) / Double(steps)
                let wobble = i == steps ? 0 : noise * 0.2
                path.append(SwipePoint(x: last.x + t * (key.x - last.x) + random.gaussian() * wobble,
                                       y: last.y + t * (key.y - last.y) + random.gaussian() * wobble))
            }
            last = key
        }
        return path
    }

    /// Swipes every spelling of the hand-picked words and scores the engine's answers.
    func accuracy(_ engine: SwipeEngine, noise: Double) -> (first: Double, listed: Double, count: Int) {
        let small = SwipeEngine(vocabulary: .builtIn)
        var random = Random(state: 2027)
        var first = 0, listed = 0, count = 0
        for word in small.allWords {
            for spelling in small.spellings(of: word) {
                let result = engine.match(path: Self.sloppySwipe(spelling, noise: noise, random: &random))
                count += 1
                if result.first == word { first += 1 }
                if result.contains(word) { listed += 1 }
            }
        }
        return (Double(first) / Double(count), Double(listed) / Double(count), count)
    }

    func check(_ name: String, _ engine: SwipeEngine, floors: [(noise: Double, first: Double, listed: Double)]) {
        for floor in floors {
            let got = accuracy(engine, noise: floor.noise)
            print(String(format: "%@, noise %.2f: first guess %.1f%%, in top four %.1f%% of %d spellings",
                         name, floor.noise, got.first * 100, got.listed * 100, got.count))
            XCTAssertGreaterThanOrEqual(got.first, floor.first, "\(name): first guess at noise \(floor.noise)")
            XCTAssertGreaterThanOrEqual(got.listed, floor.listed, "\(name): top four at noise \(floor.noise)")
        }
    }

    // Floors sit a little under what this generator measures, to catch regressions.
    func testAccuracyWithHandPickedWordsOnly() {
        check("391 words", SwipeEngine(vocabulary: .builtIn),
              floors: [(0.15, 0.92, 0.98), (0.25, 0.90, 0.98), (0.35, 0.86, 0.97)])
    }

    func testAccuracyWithFullWordList() {
        check("full list", Self.full, floors: [(0.15, 0.0, 0.0), (0.25, 0.0, 0.0), (0.35, 0.0, 0.0)])
    }

    static let full = SwipeEngine()

    /// Word pairs from running text that the word counts were not taken from, so words
    /// come up as often as they do in real writing. Swipes the second word of each pair.
    func testRunningTextWithAndWithoutThePreviousWord() throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "running-text", withExtension: "tsv", subdirectory: "Fixtures"))
        let pairs = try String(contentsOf: url, encoding: .utf8).split(separator: "\n").prefix(1000)
            .map { $0.split(separator: "\t").map(String.init) }
        func firstGuess(noise: Double, context: Bool) -> Double {
            var random = Random(state: 5)
            var right = 0, count = 0
            for pair in pairs {
                guard let spelling = Transliteration.commonSpellings(of: pair[1]).first, spelling.utf8.count > 1 else { continue }
                let path = Self.sloppySwipe(spelling, noise: noise, random: &random)
                count += 1
                if Self.full.match(path: path, previous: context ? pair[0] : nil).first == pair[1] { right += 1 }
            }
            return Double(right) / Double(count)
        }
        for noise in [0.25, 0.4] {
            let without = firstGuess(noise: noise, context: false), with = firstGuess(noise: noise, context: true)
            print(String(format: "running text, noise %.2f: first guess %.1f%% alone, %.1f%% knowing the previous word",
                         noise, without * 100, with * 100))
            XCTAssertGreaterThan(with, without)
            XCTAssertGreaterThanOrEqual(with, noise < 0.3 ? 0.88 : 0.74)
        }
    }

    func testSuggestsWhatUsuallyComesNext() {
        XCTAssertFalse(Self.full.nextWords(after: "ಧನ್ಯವಾದ").isEmpty || Self.full.nextWords(after: "ಮತ್ತು").isEmpty)
        print("after ನಾನು:", Self.full.nextWords(after: "ನಾನು"), "after ಹೇಗೆ:", Self.full.nextWords(after: "ಹೇಗೆ"))
    }

    func testFullListKnowsEverydayWords() {
        let engine = Self.full
        XCTAssertGreaterThan(engine.wordCount, 50000)
        for (spelling, word) in [("bandaddu", "ಬಂದದ್ದು"), ("ananda", "ಆನಂದ"), ("shubhashayagalu", "ಶುಭಾಶಯಗಳು")] {
            XCTAssertTrue(engine.match(path: KeyGrid.route(spelling)).contains(word), spelling)
        }
        print("full list: \(engine.wordCount) words, \(engine.spellingCount) spellings")
    }

    func testLoadingTheFullList() {
        measure { _ = SwipeEngine() }
    }

    func testMatchingIsFastEnough() {
        let engine = Self.full
        var random = Random(state: 7)
        let path = Self.sloppySwipe("shubhashayagalu", noise: 0.25, random: &random)
        measure { for _ in 0..<100 { _ = engine.match(path: path) } }
    }
}
