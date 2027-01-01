import Foundation

/// A position on the keyboard, measured in key widths from the left edge of the Q key.
/// Rows are `KeyGrid.rowHeight` apart, so the top row's centre is at y = 0.65.
public struct SwipePoint: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

/// The QWERTY layout the recogniser assumes.
public enum KeyGrid {
    public static let rows = ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
    /// How far each row starts from the left edge, in key widths.
    public static let rowInsets = [0.0, 0.5, 1.5]
    public static let rowHeight = 1.3

    /// Key centres for a to z, in that order.
    static let centers: [SwipePoint] = {
        var list = [SwipePoint](repeating: SwipePoint(x: 0, y: 0), count: 26)
        for (r, row) in rows.enumerated() {
            for (i, key) in row.utf8.enumerated() {
                list[Int(key) - 97] = SwipePoint(x: Double(i) + rowInsets[r] + 0.5, y: (Double(r) + 0.5) * rowHeight)
            }
        }
        return list
    }()

    public static func center(of key: Character) -> SwipePoint? {
        guard let a = key.asciiValue, a >= 97, a <= 122 else { return nil }
        return centers[Int(a) - 97]
    }

    /// The ideal swipe for a spelling: the centre of each letter, with doubled letters merged.
    public static func route(_ spelling: String) -> [SwipePoint] {
        var out: [SwipePoint] = []
        appendRoute(spelling.utf8, to: &out)
        return out
    }

    static func appendRoute<S: Sequence>(_ letters: S, to out: inout [SwipePoint]) where S.Element == UInt8 {
        var previous: UInt8 = 0
        for c in letters where c != previous && c >= 97 && c <= 122 {
            previous = c
            out.append(centers[Int(c) - 97])
        }
    }
}

/// Matches swipe paths and tapped letters against the word list.
public final class SwipeEngine {
    public enum Vocabulary {
        /// The few hundred hand-picked words and phrases only.
        case builtIn
        /// The hand-picked words plus the large list counted from a text collection.
        case full
    }

    static let sampleCount = 40

    // Scoring weights. The two for word counts were tuned on computer-made swipes of
    // word pairs from running text that the counts were not taken from.
    /// Score lost for each tenfold drop in how often a word is used.
    static let frequencyWeight = 0.5
    /// Score gained for each tenfold rise in use when the word follows the previous one.
    static let contextWeight = 1.0
    static let shapeScale = 0.22
    static let endWeight = 0.45
    static let lengthWeight = 0.35
    /// Score English words lose, so that Kannada wins unless the swipe clearly fits an English
    /// word better. Smaller after an English word, when the next is likely English too.
    var englishPenalty = 1.0
    var englishPenaltyAfterEnglish = 0.3
    /// When the four best are all Kannada, the best English word still takes the last place if
    /// it scores within this much of the best word, so it can be picked from the suggestions.
    var englishSlotMargin = 2.5

    /// One English spelling of one word. The letters live in `letters`, to keep memory low:
    /// the keyboard extension has a tight limit and the full list has a few hundred thousand.
    private struct Template {
        var word: Int32
        var offset: Int32
        var count: Int32
        /// Length of the ideal swipe, in key widths.
        var length: Double
    }

    private var words: [String] = []
    private var bonus: [Double] = []
    private var byWord: [String: Int32] = [:]
    /// Each word's spellings sit together in `templates`, except ones learned later.
    private var firstTemplate: [Int32] = []
    private var templateCount: [Int32] = []
    private var extraTemplates: [Int32: [Int32]] = [:]

    private var letters: [UInt8] = []
    private var templates: [Template] = []
    /// Template numbers grouped by first and last letter, so a swipe only looks at
    /// spellings that start and end near where the finger did.
    private var buckets = [[Int32]](repeating: [], count: 26 * 26)
    private var following: [String: [String]] = [:]

    /// How often each word appears in the counted text; 0 for words that are not in it.
    private var uses: [Float] = []
    private var topUses = 1.0
    private var totalUses = 0.0
    /// Word pairs from the counted text, sorted: previous word in the top half, next in the bottom.
    private var pairKeys: [UInt64] = []
    private var pairUses: [Float] = []
    /// The English words' numbers. They are added after the Kannada ones, in one block.
    private var english: Range<Int32> = 0..<0

    /// - Parameters:
    ///   - learned: words the user added earlier, each with the spelling they typed.
    ///   - model: a folder holding other `kn-words.tsv` and `kn-pairs.tsv` files to use for the
    ///     large list in place of the built-in ones. Made with `tools/mix-model.py`.
    ///   - english: with the full vocabulary, also match common English words.
    public init(vocabulary: Vocabulary = .full, learned: [(word: String, spelling: String)] = [], model: URL? = nil,
                english: Bool = true) {
        for tier in WordList.tiers {
            for word in tier.words.split(whereSeparator: \.isWhitespace) {
                add(String(word), bonus: tier.bonus)
            }
        }
        for phrase in WordList.phrases {
            let words = phrase.split(separator: " ").map(String.init)
            for (i, word) in words.enumerated() {
                add(word, bonus: 0)
                if i > 0, !(following[words[i - 1]]?.contains(word) ?? false) {
                    following[words[i - 1], default: []].append(word)
                }
            }
        }
        if vocabulary == .full { addCountedWords(from: model) }
        if vocabulary == .full, english { addEnglishWords() }
        for item in learned { add(item.word, bonus: 1, extraSpelling: item.spelling) }
    }

    public var wordCount: Int { words.count }
    public var spellingCount: Int { templates.count }
    public var pairCount: Int { pairKeys.count }
    public var allWords: [String] { words }
    public func knows(_ word: String) -> Bool { byWord[word] != nil }
    public var englishWordCount: Int { english.count }
    public func isEnglish(_ word: String) -> Bool { byWord[word].map(english.contains) ?? false }

    public func spellings(of word: String) -> [String] {
        guard let w = byWord[word] else { return [] }
        return templateNumbers(of: w).map(spelling)
    }

    /// Words that often come after `word`, from the built-in phrases.
    public func nextWords(after word: String) -> [String] {
        var out = following[word] ?? []
        if let w = byWord[word] {
            for next in followers(of: w).sorted(by: { $0.uses > $1.uses }).prefix(6)
            where !out.contains(words[Int(next.word)]) {
                out.append(words[Int(next.word)])
            }
        }
        return out
    }

    /// Remembers that `spelling` means `word`, so it can be swiped from now on.
    /// - Returns: false if nothing changed.
    @discardableResult
    public func learn(word: String, spelling: String) -> Bool {
        guard word != spelling else { return false }
        let before = templates.count
        add(word, bonus: 1, extraSpelling: spelling)
        return templates.count > before
    }

    // MARK: Building

    /// The large list: one word and its count per line, most common first.
    private static func file(_ name: String, in model: URL?) -> Data? {
        let url = model?.appendingPathComponent(name + ".tsv") ?? Bundle.module.url(forResource: name, withExtension: "tsv")
        return url.flatMap { try? Data(contentsOf: $0) }
    }

    static func countedWords(from model: URL? = nil) -> [(word: String, count: Double)] {
        guard let data = file("kn-words", in: model) else { return [] }
        var out: [(String, Double)] = []
        String(decoding: data, as: UTF8.self).enumerateLines { line, _ in
            let parts = line.split(separator: "\t")
            guard parts.count == 2, let count = Double(parts[1]), count > 0 else { return }
            out.append((String(parts[0]), count))
        }
        return out
    }

    private func addCountedWords(from model: URL?) {
        let counted = Self.countedWords(from: model)
        guard let top = counted.first?.count else { return }
        topUses = top
        var numbers: [Int32] = []
        numbers.reserveCapacity(counted.count)
        defer { addPairs(numbers, from: model) }
        for (word, count) in counted {
            totalUses += count
            defer {
                let w = byWord[word]!
                numbers.append(w)
                uses[Int(w)] = Float(count)
            }
            // The most common word scores 1.5, like the first hand-picked group.
            let score = 1.5 + Self.frequencyWeight * (log10(count) - log10(top))
            if let known = byWord[word] {
                bonus[Int(known)] = max(bonus[Int(known)], score)
            } else {
                add(word, bonus: score, compact: true)
            }
        }
    }

    /// The English list: one word and its count per line, most common first.
    static func countedEnglish() -> [(word: String, count: Double)] {
        guard let url = Bundle.module.url(forResource: "en-words", withExtension: "tsv"),
              let data = try? Data(contentsOf: url) else { return [] }
        var out: [(String, Double)] = []
        String(decoding: data, as: UTF8.self).enumerateLines { line, _ in
            let parts = line.split(separator: "\t")
            guard parts.count == 2, let count = Double(parts[1]), count > 0 else { return }
            out.append((String(parts[0]), count))
        }
        return out
    }

    /// Common English words, so mixed Kannada and English chat works without switching keyboards.
    /// Each is spelled by its own letters, without apostrophes: "dont" gives "don't".
    private func addEnglishWords() {
        let counted = Self.countedEnglish()
        guard let top = counted.first?.count else { return }
        let start = Int32(words.count)
        for (word, count) in counted {
            let spelling = word.lowercased().filter { $0 != "'" }
            guard byWord[word] == nil, spelling.utf8.count > 1 else { continue }
            let w = Int32(words.count)
            words.append(word)
            // Scored like the Kannada list: the most common word gets 1.5.
            bonus.append(1.5 + Self.frequencyWeight * (log10(count) - log10(top)))
            uses.append(0)
            byWord[word] = w
            firstTemplate.append(Int32(templates.count))
            templateCount.append(0)
            put(w, spelling)
        }
        english = start..<Int32(words.count)
    }

    /// Reads the pair list: previous word's line, next word's line and count, as digits.
    private func addPairs(_ numbers: [Int32], from model: URL?) {
        guard let data = Self.file("kn-pairs", in: model) else { return }
        var found: [(key: UInt64, uses: Float)] = []
        found.reserveCapacity(400_000)
        var fields = [0, 0, 0], field = 0
        for byte in data {
            if byte >= 48, byte <= 57 {
                fields[field] = fields[field] * 10 + Int(byte - 48)
            } else if byte == 9 {
                field = min(field + 1, 2)
            } else if byte == 10 {
                if field == 2, fields[0] < numbers.count, fields[1] < numbers.count {
                    found.append((UInt64(numbers[fields[0]]) << 32 | UInt64(numbers[fields[1]]), Float(fields[2])))
                }
                fields = [0, 0, 0]
                field = 0
            }
        }
        found.sort { $0.key < $1.key }
        pairKeys = found.map(\.key)
        pairUses = found.map(\.uses)
    }

    /// The words seen after `previous` in the counted text, each with how many times
    /// it would be used in the whole text if it always followed at that rate.
    private func followers(of previous: Int32) -> [(word: Int32, uses: Double)] {
        guard uses[Int(previous)] > 0 else { return [] }
        let from = UInt64(previous) << 32
        var low = 0, high = pairKeys.count
        while low < high {
            let middle = (low + high) / 2
            if pairKeys[middle] < from { low = middle + 1 } else { high = middle }
        }
        var out: [(Int32, Double)] = []
        let scale = totalUses / Double(uses[Int(previous)])
        while low < pairKeys.count, pairKeys[low] >> 32 == UInt64(previous) {
            out.append((Int32(truncatingIfNeeded: pairKeys[low]), Double(pairUses[low]) * scale))
            low += 1
        }
        return out
    }

    private func add(_ word: String, bonus score: Double, extraSpelling: String? = nil, compact: Bool = false) {
        if let known = byWord[word] {
            if let extraSpelling { put(known, extraSpelling) }
            return
        }
        let w = Int32(words.count)
        words.append(word)
        bonus.append(score)
        uses.append(0)
        byWord[word] = w
        firstTemplate.append(Int32(templates.count))
        templateCount.append(0)
        let list = compact ? Transliteration.commonSpellings(of: word) : Transliteration.spellings(of: word)
        for s in list { put(w, s) }
        if let extraSpelling { put(w, extraSpelling) }
    }

    private func put(_ w: Int32, _ spelling: String) {
        let bytes = Array(spelling.utf8)
        guard let first = bytes.first, let last = bytes.last,
              bytes.allSatisfy({ $0 >= 97 && $0 <= 122 }),
              !templateNumbers(of: w).contains(where: { matches($0, bytes) }) else { return }
        var route: [SwipePoint] = []
        KeyGrid.appendRoute(bytes, to: &route)
        let t = Int32(templates.count)
        templates.append(Template(word: w, offset: Int32(letters.count), count: Int32(bytes.count),
                                  length: Self.length(route)))
        letters.append(contentsOf: bytes)
        buckets[Int(first - 97) * 26 + Int(last - 97)].append(t)
        if firstTemplate[Int(w)] + templateCount[Int(w)] == t {
            templateCount[Int(w)] += 1
        } else {
            extraTemplates[w, default: []].append(t)
        }
    }

    private func templateNumbers(of w: Int32) -> [Int32] {
        let start = firstTemplate[Int(w)]
        return Array(start..<start + templateCount[Int(w)]) + (extraTemplates[w] ?? [])
    }

    private func spellingBytes(_ t: Int32) -> ArraySlice<UInt8> {
        let template = templates[Int(t)]
        return letters[Int(template.offset)..<Int(template.offset + template.count)]
    }

    private func spelling(_ t: Int32) -> String { String(decoding: spellingBytes(t), as: UTF8.self) }

    private func matches(_ t: Int32, _ bytes: [UInt8]) -> Bool {
        Int(templates[Int(t)].count) == bytes.count && spellingBytes(t).elementsEqual(bytes)
    }

    // MARK: Swipes

    /// The most likely words for a swipe, best first. At most four.
    /// - Parameters:
    ///   - path: the finger's positions, in key widths.
    ///   - previous: the word before the cursor, used to favour common phrases.
    public func match(path: [SwipePoint], previous: String? = nil) -> [String] {
        guard let a = path.first, let z = path.last else { return [] }
        let p = Self.resample(path)
        let length = Self.length(path)
        let expected = Set((previous.flatMap { following[$0] } ?? []).compactMap { byWord[$0] })
        let afterEnglish = previous?.unicodeScalars.contains { $0.isASCII && $0.properties.isAlphabetic } ?? false
        let penalty = afterEnglish ? englishPenaltyAfterEnglish : englishPenalty
        // Words that often follow the previous one score as if they were that much more common.
        var inContext: [Int32: Double] = [:]
        if let before = previous.flatMap({ byWord[$0] }) {
            for next in followers(of: before) {
                let w = Int(next.word)
                inContext[next.word] = bonus[w] + Self.contextWeight * log10(1 + next.uses / Double(uses[w]))
            }
        }
        // For each word: its best score, and the earliest spelling that was in range.
        var best: [Int32: (score: Double, seen: Int32)] = [:]
        var route: [SwipePoint] = []

        for first in 0..<26 {
            let da = Self.distance(a, KeyGrid.centers[first])
            if da > 1.7 { continue }
            for last in 0..<26 {
                let dz = Self.distance(z, KeyGrid.centers[last])
                if dz > 1.9 { continue }
                let ends = (da * da + dz * dz) * Self.endWeight
                for t in buckets[first * 26 + last] {
                    let template = templates[Int(t)]
                    let dl = abs(length - template.length)
                    if dl > 1.6 + 0.4 * template.length { continue }
                    route.removeAll(keepingCapacity: true)
                    KeyGrid.appendRoute(spellingBytes(t), to: &route)
                    let d = Self.meanDistance(p, toResampled: route, length: template.length)
                    let score = -(d * d) / Self.shapeScale - ends - dl * Self.lengthWeight
                        + (inContext[template.word] ?? bonus[Int(template.word)]) + (expected.contains(template.word) ? 1.5 : 0)
                        - (english.contains(template.word) ? penalty : 0)
                    if let old = best[template.word] {
                        best[template.word] = (max(old.score, score), min(old.seen, t))
                    } else {
                        best[template.word] = (score, t)
                    }
                }
            }
        }
        // Equal scores go to the word whose spelling comes first in the list.
        let ranked = best.sorted {
            $0.value.score != $1.value.score ? $0.value.score > $1.value.score : $0.value.seen < $1.value.seen
        }
        var top = Array(ranked.prefix(4))
        if !top.contains(where: { english.contains($0.key) }),
           let first = ranked.first, let word = ranked.first(where: { english.contains($0.key) }),
           word.value.score >= first.value.score - englishSlotMargin {
            if top.count == 4 { top.removeLast() }
            top.append(word)
        }
        return top.map { words[Int($0.key)] }
    }

    // MARK: Tapped letters

    /// Choices for letters tapped one at a time: known words spelled this way, the rule-based
    /// conversion, known words that start this way, and last the English letters unchanged.
    public func typed(_ latin: String) -> [String] {
        let typed = Array(latin.utf8)
        var exact = Set<Int32>(), starting = Set<Int32>()
        if let first = typed.first, first >= 97, first <= 122 {
            // Every spelling that starts with this letter is in one of these 26 groups.
            for last in 0..<26 {
                for t in buckets[Int(first - 97) * 26 + last] where Int(templates[Int(t)].count) >= typed.count {
                    // Tapped letters stay English as typed, so English words are not offered here.
                    guard spellingBytes(t).starts(with: typed), !english.contains(templates[Int(t)].word) else { continue }
                    let w = templates[Int(t)].word
                    starting.insert(w)
                    if Int(templates[Int(t)].count) == typed.count { exact.insert(w) }
                }
            }
        }
        func ranked(_ set: Set<Int32>) -> [String] {
            set.sorted { bonus[Int($0)] != bonus[Int($1)] ? bonus[Int($0)] > bonus[Int($1)] : $0 < $1 }
                .map { words[Int($0)] }
        }
        var seen = Set<String>()
        let all = ranked(exact) + [Transliteration.toKannada(latin)] + ranked(starting)
        return Array(all.filter { seen.insert($0).inserted }.prefix(3)) + [latin]
    }

    // MARK: Geometry

    static func distance(_ a: SwipePoint, _ b: SwipePoint) -> Double {
        ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)).squareRoot()
    }

    public static func length(_ path: [SwipePoint]) -> Double {
        var total = 0.0
        for i in path.indices.dropFirst() { total += distance(path[i], path[i - 1]) }
        return total
    }

    /// The path as `sampleCount` evenly spaced points.
    static func resample(_ path: [SwipePoint]) -> [SwipePoint] {
        var out: [SwipePoint] = []
        out.reserveCapacity(sampleCount)
        walk(path, length: length(path)) { out.append($0) }
        return out
    }

    /// The average gap between `samples` and the same number of evenly spaced points on `path`.
    private static func meanDistance(_ samples: [SwipePoint], toResampled path: [SwipePoint], length: Double) -> Double {
        var total = 0.0
        var i = 0
        walk(path, length: length) {
            total += distance(samples[i], $0)
            i += 1
        }
        return total / Double(sampleCount)
    }

    /// Calls `visit` with `sampleCount` evenly spaced points along `path`.
    private static func walk(_ path: [SwipePoint], length total: Double, _ visit: (SwipePoint) -> Void) {
        let n = sampleCount
        guard total > 0 else {
            for _ in 0..<n { visit(path[0]) }
            return
        }
        visit(path[0])
        var made = 1
        let step = total / Double(n - 1)
        var carried = 0.0
        for i in path.indices.dropFirst() {
            var a = path[i - 1]
            let b = path[i]
            var segment = distance(a, b)
            while segment != 0, carried + segment >= step, made < n {
                let t = (step - carried) / segment
                a = SwipePoint(x: a.x + t * (b.x - a.x), y: a.y + t * (b.y - a.y))
                visit(a)
                made += 1
                segment = distance(a, b)
                carried = 0
            }
            carried += segment
        }
        while made < n {
            visit(path[path.count - 1])
            made += 1
        }
    }
}
