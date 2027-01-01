import XCTest
@testable import KannadaSwipeCore

final class TypingSessionTests: XCTestCase {
    /// A stand-in text field. `deleteBy` copies the ways real apps handle backspace.
    final class FakeDocument: TextDocument {
        enum DeleteBy { case character, scalar }
        var text = ""
        var deleteBy = DeleteBy.character
        /// When true, `textBeforeCursor` only catches up when `flush()` is called.
        var reportsLate = false
        private var reported = ""

        var textBeforeCursor: String { reportsLate ? reported : text }
        func insert(_ s: String) { text += s; selectedText = nil }
        func deleteBackward() {
            guard !text.isEmpty else { return }
            switch deleteBy {
            case .character: text.removeLast()
            case .scalar: text.unicodeScalars.removeLast()
            }
        }
        func flush() { reported = text }

        /// Selects the last `word` in the text, as a double tap on it would. Text after the
        /// selection is kept aside, as a real field keeps it after the cursor.
        var selectedText: String?
        private(set) var after = ""
        func select(_ word: String) {
            let range = text.range(of: word, options: .backwards)!
            after = String(text[range.upperBound...])
            text = String(text[..<range.lowerBound])
            selectedText = word
        }
        var whole: String { text + (selectedText ?? "") + after }
    }

    var doc: FakeDocument!
    var session: TypingSession!

    override func setUp() {
        doc = FakeDocument()
        session = TypingSession(engine: SwipeEngine(vocabulary: .builtIn), document: doc)
    }

    func swipe(_ spelling: String) { session.swipe(path: KeyGrid.route(spelling)) }
    func tap(_ letters: String) { letters.forEach(session.tap(letter:)) }

    func testSwipeInsertsBestGuessAndSpace() {
        swipe("namaskara")
        XCTAssertEqual(doc.text, "ನಮಸ್ಕಾರ ")
        XCTAssertEqual(session.highlighted, "ನಮಸ್ಕಾರ")
        XCTAssertEqual(session.suggestions.first, "ನಮಸ್ಕಾರ")
        swipe("kannada")
        XCTAssertEqual(doc.text, "ನಮಸ್ಕಾರ ಕನ್ನಡ ")
    }

    func testGreetingFromTheHandover() {
        doc.text = "ನಿಮಗೂ ಹೊಸ ವರ್ಷದ "
        swipe("shubhashayagalu")
        XCTAssertEqual(doc.text, "ನಿಮಗೂ ಹೊಸ ವರ್ಷದ ಶುಭಾಶಯಗಳು ")
    }

    func testTappingASuggestionReplacesTheSwipedWord() {
        for mode in [FakeDocument.DeleteBy.character, .scalar] {
            setUp()
            doc.deleteBy = mode
            doc.text = "ಅಣ್ಣ "
            swipe("madi")
            let other = session.suggestions[1]
            session.pick(other)
            XCTAssertEqual(doc.text, "ಅಣ್ಣ \(other) ")
            XCTAssertEqual(session.highlighted, other)
            session.pick("ಮಾಡಿ")
            XCTAssertEqual(doc.text, "ಅಣ್ಣ ಮಾಡಿ ")
        }
    }

    func testDeleteAfterSwipeRemovesTheWholeWord() {
        for mode in [FakeDocument.DeleteBy.character, .scalar] {
            setUp()
            doc.deleteBy = mode
            doc.text = "ಹೊಸ "
            swipe("shubhashayagalu")
            session.delete()
            XCTAssertEqual(doc.text, "ಹೊಸ ")
            XCTAssertTrue(session.candidates.isEmpty)
            session.delete()
            XCTAssertEqual(doc.text, "ಹೊಸ")
        }
    }

    func testDeleteWordRemovesOneWordAtATime() {
        for mode in [FakeDocument.DeleteBy.character, .scalar] {
            setUp()
            doc.deleteBy = mode
            doc.text = "ಹೊಸ ವರ್ಷದ,  "
            session.deleteWord()
            XCTAssertEqual(doc.text, "ಹೊಸ ")
            session.deleteWord()
            XCTAssertEqual(doc.text, "")
            session.deleteWord()
            XCTAssertEqual(doc.text, "")
        }
        doc.text = "ಮನೆ\n"
        session.deleteWord()
        XCTAssertEqual(doc.text, "ಮನೆ")
    }

    func testDeleteWordAfterSwipeAndWhileTapping() {
        doc.text = "ಅಣ್ಣ "
        swipe("namaskara")
        session.deleteWord()
        XCTAssertEqual(doc.text, "ಅಣ್ಣ ")
        XCTAssertNil(session.swiped)
        tap("man")
        session.deleteWord()
        XCTAssertEqual(doc.text, "ಅಣ್ಣ ")
        XCTAssertEqual(session.composing, "")
    }

    func testHeldDeleteSpeedsUpThenDeletesWords() {
        var repeat_ = DeleteRepeat()
        var held = DeleteRepeat.firstDelay
        var waits: [TimeInterval] = []
        var units: [DeleteRepeat.Unit] = []
        while held < 2 {
            let step = repeat_.next(heldFor: held)
            waits.append(step.wait)
            units.append(step.unit)
            held += step.wait
        }
        XCTAssertEqual(units.first, .character)
        XCTAssertEqual(units.last, .word)
        let characters = units.filter { $0 == .character }.count
        XCTAssertGreaterThanOrEqual(characters, 5)
        XCTAssertEqual(units.firstIndex(of: .word), characters, "characters first, then only words")
        XCTAssertLessThan(waits[characters - 1], waits[0], "repeats get faster")
    }

    /// Words the session reports for the optional word count, with take-backs netted out.
    func testWordsUsedAreReportedAndTakenBack() {
        var used: [String: Int] = [:]
        session.onWordUsed = { used[$0, default: 0] += $1 }
        swipe("namaskara")
        swipe("kannada")
        session.delete()                    // removes ಕನ್ನಡ: taken back
        swipe("madi")
        let other = session.suggestions[1]
        session.pick(other)                 // replaces the swiped word
        tap("mane")
        session.space()                     // tapped letters become ಮನೆ
        session.pick("ಬಾ")                  // a next-word suggestion
        XCTAssertEqual(used.filter { $0.value != 0 }, ["ನಮಸ್ಕಾರ": 1, other: 1, "ಮನೆ": 1, "ಬಾ": 1])
    }

    func testDeleteInAnAppThatReportsLate() {
        doc.text = "ಹೊಸ "
        doc.reportsLate = true
        doc.flush()
        swipe("mane")
        doc.flush()
        session.delete()
        XCTAssertEqual(doc.text, "ಹೊಸ ")
    }

    func testTappedLettersBecomeKannadaOnSpace() {
        tap("mane")
        XCTAssertEqual(doc.text, "mane")
        XCTAssertEqual(session.suggestions.first, "ಮನೆ")
        XCTAssertEqual(session.suggestions.last, "mane")
        session.space()
        XCTAssertEqual(doc.text, "ಮನೆ ")
        XCTAssertEqual(session.composing, "")
    }

    func testDeleteWhileTappingRemovesOneLetter() {
        tap("manx")
        session.delete()
        XCTAssertEqual(doc.text, "man")
        XCTAssertEqual(session.composing, "man")
        session.delete(); session.delete(); session.delete()
        XCTAssertEqual(doc.text, "")
        XCTAssertTrue(session.suggestions.isEmpty)
    }

    func testNewWordIsLearnedAndCanBeSwiped() {
        var saved: [(String, String)] = []
        session.onLearn = { saved.append(($0, $1)) }
        tap("gireesh")
        session.space()
        XCTAssertEqual(doc.text, "ಗಿರೀಶ್ ")
        XCTAssertEqual(saved.map(\.0), ["ಗಿರೀಶ್"])
        XCTAssertEqual(saved.map(\.1), ["gireesh"])
        swipe("gireesh")
        XCTAssertEqual(doc.text, "ಗಿರೀಶ್ ಗಿರೀಶ್ ")
    }

    func testEnglishWordCanBeKept() {
        tap("ok")
        session.pick("ok")
        XCTAssertEqual(doc.text, "ok ")
    }

    func testPunctuationHugsTheWord() {
        swipe("mane")
        session.punctuation(",")
        XCTAssertEqual(doc.text, "ಮನೆ, ")
        swipe("uta")
        session.punctuation("?")
        session.punctuation("!")
        XCTAssertEqual(doc.text, "ಮನೆ, ಊಟ?! ")
        session.newline()
        XCTAssertEqual(doc.text, "ಮನೆ, ಊಟ?!\n")
    }

    func testPunctuationAfterTypedSpaceStaysPut() {
        doc.text = "a "
        session.punctuation(".")
        XCTAssertEqual(doc.text, "a .")
    }

    func testSpaceAfterSwipeDoesNotDouble() {
        swipe("mane")
        session.space()
        XCTAssertEqual(doc.text, "ಮನೆ ")
        session.space()
        XCTAssertEqual(doc.text, "ಮನೆ  ")
    }

    func testSwipeAfterTappedLettersCommitsThemFirst() {
        tap("nanna")
        swipe("mane")
        XCTAssertEqual(doc.text, "ನನ್ನ ಮನೆ ")
    }

    func testNextWordSuggestions() {
        doc.text = "ಹೊಸ "
        XCTAssertEqual(session.suggestions, ["ವರ್ಷದ"])
        session.pick("ವರ್ಷದ")
        XCTAssertEqual(doc.text, "ಹೊಸ ವರ್ಷದ ")
        XCTAssertNil(session.highlighted)
        XCTAssertTrue(session.suggestions.contains("ಶುಭಾಶಯಗಳು"))
    }

    func testDigitsAndSymbols() {
        swipe("mane")
        session.insertPlain("5")
        XCTAssertEqual(doc.text, "ಮನೆ 5")
        session.insertPlain("(")
        swipe("uta")
        XCTAssertEqual(doc.text, "ಮನೆ 5(ಊಟ ")
    }

    func testCursorMoveForgetsTheSwipe() {
        swipe("mane")
        doc.text = "something else"
        session.documentChanged()
        XCTAssertNil(session.highlighted)
        session.delete()
        XCTAssertEqual(doc.text, "something els")
    }

    func testNoMatchInsertsNothing() {
        XCTAssertFalse(session.swipe(path: [SwipePoint(x: 40, y: 40), SwipePoint(x: 60, y: 60)]))
        XCTAssertEqual(doc.text, "")
    }

    func testCapitalOrEnglishModeKeepsTappedLettersEnglish() {
        tap("Ravi")
        session.space()
        tap("mane")
        session.space()
        XCTAssertEqual(doc.text, "Ravi ಮನೆ ")
        session.typesEnglish = true
        tap("mane")
        session.space()
        XCTAssertEqual(doc.text, "Ravi ಮನೆ mane ")
        XCTAssertTrue(session.suggestions.isEmpty)
    }

    func testSwitchingToEnglishFavoursEnglishSwipes() {
        let full = SwipeEngine()
        session.engine = full
        swipe("are")
        XCTAssertNotEqual(doc.text, "are ", "Kannada wins a swipe that fits both")
        session.deleteWord()
        session.typesEnglish = true
        session.swipe(path: KeyGrid.route("are"), capital: true)
        XCTAssertEqual(doc.text, "Are ")
        swipe("you")
        XCTAssertEqual(doc.text, "Are you ")
    }

    func testTappedEnglishWordStaysEnglish() {
        session.engine = SwipeEngine()
        tap("hello")
        XCTAssertEqual(session.suggestions.first, "hello")
        session.space()
        tap("mane")
        session.space()
        XCTAssertEqual(doc.text, "hello ಮನೆ ")
    }

    func testSelectingAWordOffersWhatItsSwipeOffered() {
        swipe("mane")
        let offered = session.candidates
        XCTAssertGreaterThan(offered.count, 1)
        swipe("namaskara")
        doc.select("ಮನೆ")
        session.documentChanged()
        XCTAssertEqual(session.selected, "ಮನೆ")
        XCTAssertEqual(Array(session.suggestions.prefix(offered.count - 1)), Array(offered.dropFirst()))
        XCTAssertNil(session.highlighted)
        session.pick(offered[1])
        XCTAssertEqual(doc.whole, offered[1] + " ನಮಸ್ಕಾರ ")
        XCTAssertNil(session.selected)
    }

    func testSelectingAWordThatWasNotSwipedStillOffersLookalikes() {
        doc.text = "ಮನೆ ನಮಸ್ಕಾರ "
        doc.select("ಮನೆ")
        session.documentChanged()
        XCTAssertFalse(session.suggestions.isEmpty)
        XCTAssertFalse(session.suggestions.contains("ಮನೆ"))
        doc.selectedText = nil
        session.documentChanged()
        XCTAssertNil(session.selected)
    }

    func testSavedEngineGuessesTheSame() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("kn-engine-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: file) }
        let built = SwipeEngine.full(savedAt: file, stamp: "a")
        let started = Date()
        let saved = try XCTUnwrap(SwipeEngine(saved: file, stamp: "a"))
        print("saved engine read in \(Date().timeIntervalSince(started)) s")
        XCTAssertNil(SwipeEngine(saved: file, stamp: "b"), "a copy from another version is not used")
        XCTAssertEqual(saved.wordCount, built.wordCount)
        XCTAssertEqual(saved.pairCount, built.pairCount)
        for spelling in ["namaskara", "hegiddira", "madtini", "meeting", "are", "bandiddu"] {
            let path = KeyGrid.route(spelling)
            XCTAssertEqual(saved.match(path: path, previous: "ನಾನು"), built.match(path: path, previous: "ನಾನು"))
            XCTAssertEqual(saved.typed(spelling), built.typed(spelling))
        }
        XCTAssertEqual(saved.nextWords(after: "ನಾನು"), built.nextWords(after: "ನಾನು"))
    }
}
