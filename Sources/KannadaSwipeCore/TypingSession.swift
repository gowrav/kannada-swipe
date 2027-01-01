import Foundation

/// The text field being typed into. On iPhone this wraps `UITextDocumentProxy`.
public protocol TextDocument: AnyObject {
    /// The text before the cursor. May be only the last part of a long text.
    var textBeforeCursor: String { get }
    func insert(_ text: String)
    func deleteBackward()
    /// The text the user has selected, if any. Inserting replaces it.
    var selectedText: String? { get }
}

public extension TextDocument {
    var selectedText: String? { nil }
}

/// What each key press and swipe does to the text. Holds no UI, so it can be tested on a Mac.
///
/// Behaviour, carried over from the web prototype:
/// - A swipe inserts the best guess at once. Tapping another suggestion replaces it.
/// - Delete right after a swipe removes the whole word. Holding delete removes whole words.
/// - Tapped letters appear as English, and become Kannada on space or when a suggestion is
///   tapped. That word is remembered, so it can be swiped next time.
public final class TypingSession {
    /// Can be replaced while typing, for example once the full word list has loaded.
    public var engine: SwipeEngine
    private let document: TextDocument

    /// English letters tapped so far. They are already in the document.
    public private(set) var composing = ""
    /// Choices for the current swipe or tapped letters.
    public private(set) var candidates: [String] = []
    /// The word the last swipe inserted, while it can still be replaced.
    public private(set) var swiped: String?
    /// True when the space before the cursor was added by us, not typed.
    private var autoSpaced = false
    /// The word the user has selected in the text, while `candidates` are replacements for it.
    public private(set) var selected: String?
    /// What recent swipes offered, by the word that went in, so the same choices can come back
    /// when that word is selected later.
    private var offered: [String: [String]] = [:]
    private var offeredOrder: [String] = []

    /// True when the user has switched to English: tapped letters stay as they are, and
    /// swipes favour English words.
    public var typesEnglish = false {
        didSet { if typesEnglish != oldValue { commitComposing(); swiped = nil; candidates = [] } }
    }

    /// Called when a new word or spelling is learned, so the caller can save it.
    public var onLearn: ((_ word: String, _ spelling: String) -> Void)?
    /// Called with 1 when a word goes into the text (swiped, picked, or tapped letters turned
    /// into a word), and with -1 when this session takes it back: delete right after a swipe,
    /// or another suggestion picked in its place. For the optional word count.
    public var onWordUsed: ((_ word: String, _ change: Int) -> Void)?

    public init(engine: SwipeEngine, document: TextDocument) {
        self.engine = engine
        self.document = document
    }

    /// What to show in the suggestion strip: choices for the current word, or likely next words.
    public var suggestions: [String] {
        if !candidates.isEmpty { return candidates }
        return typesEnglish ? [] : Array(engine.nextWords(after: previousWord).prefix(3))
    }

    /// The suggestion that is already in the text, or will go in on space.
    public var highlighted: String? {
        candidates.isEmpty || selected != nil ? nil : (swiped ?? candidates.first)
    }

    private var previousWord: String {
        document.textBeforeCursor.split(whereSeparator: \.isWhitespace).last.map(String.init) ?? ""
    }

    // MARK: Keys

    public func tap(letter: Character) {
        sync()
        if swiped != nil {
            swiped = nil
            candidates = []
        }
        autoSpaced = false
        selected = nil
        // English mode, a capital, or the rest of an English word: the letter goes in as it is.
        let continuesEnglish = composing.isEmpty && (document.textBeforeCursor.unicodeScalars.last.map {
            $0.isASCII && $0.properties.isAlphabetic } ?? false)
        if typesEnglish || letter.isUppercase || continuesEnglish {
            composing = ""
            candidates = []
            document.insert(String(letter))
            return
        }
        composing.append(letter)
        document.insert(String(letter))
        candidates = engine.typed(composing)
    }

    public func delete() {
        sync()
        if !composing.isEmpty {
            document.deleteBackward()
            composing.removeLast()
            candidates = composing.isEmpty ? [] : engine.typed(composing)
        } else if let word = swiped {
            removeSuffix(word + " ")
            onWordUsed?(word, -1)
            swiped = nil
            candidates = []
        } else {
            document.deleteBackward()
        }
        autoSpaced = false
    }

    /// Deletes the word before the cursor, and the spaces after it. Used when delete is held.
    public func deleteWord() {
        sync()
        if !composing.isEmpty {
            removeSuffix(composing)
            composing = ""
        } else if let word = swiped {
            removeSuffix(word + " ")
            onWordUsed?(word, -1)
        } else {
            let before = document.textBeforeCursor
            if before.last?.isNewline == true {
                document.deleteBackward()
            } else {
                let spaces = before.reversed().prefix { $0.isWhitespace && !$0.isNewline }.count
                let word = before.dropLast(spaces).reversed().prefix { !$0.isWhitespace }.count
                let suffix = String(before.suffix(spaces + word))
                if suffix.isEmpty { document.deleteBackward() } else { removeSuffix(suffix) }
            }
        }
        swiped = nil
        candidates = []
        autoSpaced = false
    }

    public func space() {
        sync()
        if !composing.isEmpty {
            pick(candidates[0])
            return
        }
        swiped = nil
        selected = nil
        candidates = []
        if !autoSpaced { document.insert(" ") }
        autoSpaced = false
    }

    /// Sentence punctuation such as a comma or full stop. After a swiped or picked word it
    /// moves in front of the space we added: "ಮನೆ " then "," gives "ಮನೆ, ".
    public func punctuation(_ mark: String) {
        commitComposing()
        if autoSpaced, document.textBeforeCursor.hasSuffix(" ") {
            document.deleteBackward()
            document.insert(mark + " ")
        } else {
            document.insert(mark)
            autoSpaced = false
        }
        swiped = nil
        candidates = []
    }

    public func newline() {
        commitComposing()
        if autoSpaced, document.textBeforeCursor.hasSuffix(" ") { document.deleteBackward() }
        document.insert("\n")
        reset()
    }

    /// Digits and symbols, inserted as they are.
    public func insertPlain(_ text: String) {
        commitComposing()
        document.insert(text)
        reset()
    }

    /// The user tapped a suggestion.
    public func pick(_ word: String) {
        sync()
        if let old = selected {
            // Inserting replaces the selected word. The space after it is already there.
            document.insert(word)
            onWordUsed?(old, -1)
            onWordUsed?(word, 1)
            selected = nil
            candidates = []
            return
        }
        if !composing.isEmpty {
            if engine.learn(word: word, spelling: composing) { onLearn?(word, composing) }
            removeSuffix(composing)
            composing = ""
            candidates = []
            swiped = nil
        } else if let old = swiped {
            removeSuffix(old + " ")
            onWordUsed?(old, -1)
            swiped = word
        } else {
            separate()
        }
        document.insert(word + " ")
        onWordUsed?(word, 1)
        autoSpaced = true
    }

    /// - Parameter path: the finger's positions, in key widths. See `SwipePoint`.
    /// - Returns: false if no word matched. Nothing is inserted then.
    ///   - capital: start the word with a capital letter, if it is an English one.
    @discardableResult
    public func swipe(path: [SwipePoint], capital: Bool = false) -> Bool {
        commitComposing()
        var result = engine.match(path: path, previous: previousWord, favourEnglish: typesEnglish)
        if capital {
            result = result.map { $0.first?.isASCII == true ? $0.prefix(1).uppercased() + $0.dropFirst() : $0 }
        }
        remember(result)
        selected = nil
        guard let best = result.first else {
            candidates = []
            swiped = nil
            return false
        }
        candidates = result
        separate()
        swiped = best
        document.insert(best + " ")
        onWordUsed?(best, 1)
        autoSpaced = true
        return true
    }

    /// Call when the text or cursor changed for a reason other than this session.
    public func documentChanged() {
        sync()
        offerReplacements()
    }

    // MARK: Helpers

    private func remember(_ choices: [String]) {
        for word in choices where offered.updateValue(choices, forKey: word) == nil { offeredOrder.append(word) }
        while offeredOrder.count > 200 { offered[offeredOrder.removeFirst()] = nil }
    }

    /// When one word is selected, offers what its swipe offered, or else the words a swipe
    /// of it could also have meant.
    private func offerReplacements() {
        let text = document.selectedText?.trimmingCharacters(in: .whitespaces) ?? ""
        guard !text.isEmpty, !text.contains(where: \.isWhitespace), text.count <= 30 else {
            if selected != nil { selected = nil; candidates = [] }
            return
        }
        guard text != selected else { return }
        let before = document.textBeforeCursor.split(whereSeparator: \.isWhitespace).last.map(String.init)
        var choices = (offered[text] ?? []).filter { $0 != text }
        for word in engine.alternatives(to: text, previous: before) where !choices.contains(word) { choices.append(word) }
        composing = ""
        swiped = nil
        selected = choices.isEmpty ? nil : text
        candidates = Array(choices.prefix(4))
    }

    private func reset() {
        composing = ""
        candidates = []
        swiped = nil
        selected = nil
        autoSpaced = false
    }

    private func commitComposing() {
        sync()
        if !composing.isEmpty { pick(candidates[0]) }
    }

    /// Forgets anything that no longer matches the text, for example after the cursor moved.
    private func sync() {
        let before = document.textBeforeCursor
        if !composing.isEmpty, !before.hasSuffix(composing) {
            composing = ""
            candidates = []
        }
        if let word = swiped, !before.hasSuffix(word + " ") {
            swiped = nil
            candidates = []
        }
        if autoSpaced, !before.hasSuffix(" ") { autoSpaced = false }
        if selected != nil, document.selectedText?.trimmingCharacters(in: .whitespaces) != selected {
            selected = nil
            candidates = []
        }
    }

    private static let openers: Set<Character> = ["(", "[", "{", "\"", "'", "“", "‘", "/", "@", "#", "-"]

    /// Adds a space if the next word would otherwise touch the text before it.
    private func separate() {
        guard let last = document.textBeforeCursor.last else { return }
        if !last.isWhitespace && !Self.openers.contains(last) { document.insert(" ") }
    }

    /// Deletes `suffix` from before the cursor. Apps differ in how much one backspace removes
    /// in Kannada (a whole syllable or one sign), so this watches the text instead of counting.
    private func removeSuffix(_ suffix: String) {
        let before = document.textBeforeCursor
        guard !suffix.isEmpty, before.hasSuffix(suffix) else { return }
        let target = before.utf16.count - suffix.utf16.count
        let limit = suffix.unicodeScalars.count
        var steps = 0
        while steps < limit {
            let current = document.textBeforeCursor
            if current.utf16.count <= target { return }
            document.deleteBackward()
            steps += 1
            if steps == 1, document.textBeforeCursor == current {
                // This app reports its text late. Fall back to counting visible characters.
                for _ in 1..<max(1, suffix.count) { document.deleteBackward() }
                return
            }
        }
    }
}
