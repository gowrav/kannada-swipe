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

    static let centers: [Character: SwipePoint] = {
        var map: [Character: SwipePoint] = [:]
        for (r, row) in rows.enumerated() {
            for (i, key) in row.enumerated() {
                map[key] = SwipePoint(x: Double(i) + rowInsets[r] + 0.5, y: (Double(r) + 0.5) * rowHeight)
            }
        }
        return map
    }()

    public static func center(of key: Character) -> SwipePoint? { centers[key] }

    /// The ideal swipe for a spelling: the centre of each letter, with doubled letters merged.
    public static func route(_ spelling: String) -> [SwipePoint] {
        var out: [SwipePoint] = []
        var previous: Character?
        for c in spelling where c != previous {
            previous = c
            if let p = centers[c] { out.append(p) }
        }
        return out
    }
}

/// Matches swipe paths and tapped letters against the word list.
public final class SwipeEngine {
    static let sampleCount = 40

    private final class Entry {
        let word: String
        let bonus: Double
        let index: Int
        var spellings: [String] = []
        init(word: String, bonus: Double, index: Int) {
            self.word = word
            self.bonus = bonus
            self.index = index
        }
    }

    private struct Template {
        let entry: Entry
        let start: SwipePoint
        let end: SwipePoint
        let length: Double
        let points: [SwipePoint]
    }

    private var entries: [Entry] = []
    private var byWord: [String: Entry] = [:]
    private var templates: [Template] = []
    private var following: [String: [String]] = [:]

    /// - Parameter learned: words the user added earlier, each with the spelling they typed.
    public init(learned: [(word: String, spelling: String)] = []) {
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
        for item in learned { add(item.word, bonus: 1, extraSpelling: item.spelling) }
    }

    public var wordCount: Int { entries.count }
    public var spellingCount: Int { templates.count }
    public var words: [String] { entries.map(\.word) }

    public func spellings(of word: String) -> [String] { byWord[word]?.spellings ?? [] }

    /// Words that often come after `word`, from the built-in phrases.
    public func nextWords(after word: String) -> [String] { following[word] ?? [] }

    /// Remembers that `spelling` means `word`, so it can be swiped from now on.
    /// - Returns: false if nothing changed.
    @discardableResult
    public func learn(word: String, spelling: String) -> Bool {
        guard word != spelling, !(byWord[word]?.spellings.contains(spelling) ?? false) else { return false }
        let before = templates.count
        add(word, bonus: 1, extraSpelling: spelling)
        return templates.count > before
    }

    private func add(_ word: String, bonus: Double, extraSpelling: String? = nil) {
        if let existing = byWord[word] {
            if let extraSpelling { put(existing, extraSpelling) }
            return
        }
        let entry = Entry(word: word, bonus: bonus, index: entries.count)
        entries.append(entry)
        byWord[word] = entry
        for s in Transliteration.spellings(of: word) { put(entry, s) }
        if let extraSpelling { put(entry, extraSpelling) }
    }

    private func put(_ entry: Entry, _ spelling: String) {
        guard !spelling.isEmpty, !entry.spellings.contains(spelling),
              spelling.allSatisfy({ $0.isASCII && $0.isLowercase }) else { return }
        entry.spellings.append(spelling)
        let route = KeyGrid.route(spelling)
        templates.append(Template(entry: entry, start: route[0], end: route[route.count - 1],
                                  length: Self.length(route), points: Self.resample(route)))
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
        let expected = previous.flatMap { following[$0] } ?? []
        var best: [Int: Double] = [:]
        var order: [Int] = []
        for t in templates {
            let da = Self.distance(a, t.start), dz = Self.distance(z, t.end)
            let dl = abs(length - t.length)
            if da > 1.7 || dz > 1.9 || dl > 1.6 + 0.4 * t.length { continue }
            var d = 0.0
            for i in 0..<Self.sampleCount { d += Self.distance(p[i], t.points[i]) }
            d /= Double(Self.sampleCount)
            let score = -(d * d) / 0.22 - (da * da + dz * dz) * 0.45 - dl * 0.35
                + t.entry.bonus + (expected.contains(t.entry.word) ? 1.5 : 0)
            if let old = best[t.entry.index] {
                if old < score { best[t.entry.index] = score }
            } else {
                best[t.entry.index] = score
                order.append(t.entry.index)
            }
        }
        // Equal scores keep the order they were found in.
        let ranked = order.enumerated().sorted {
            let l = best[$0.element]!, r = best[$1.element]!
            return l != r ? l > r : $0.offset < $1.offset
        }
        return ranked.prefix(4).map { entries[$0.element].word }
    }

    // MARK: Tapped letters

    /// Choices for letters tapped one at a time: known words spelled this way, the rule-based
    /// conversion, known words that start this way, and last the English letters unchanged.
    public func typed(_ latin: String) -> [String] {
        func hits(_ test: (String) -> Bool) -> [String] {
            entries.filter { $0.spellings.contains(where: test) }
                .sorted { $0.bonus != $1.bonus ? $0.bonus > $1.bonus : $0.index < $1.index }
                .map(\.word)
        }
        var seen = Set<String>()
        let all = hits { $0 == latin } + [Transliteration.toKannada(latin)] + hits { $0.hasPrefix(latin) }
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
        let n = sampleCount
        let total = length(path)
        guard total > 0 else { return Array(repeating: path[0], count: n) }
        var out = [path[0]]
        let step = total / Double(n - 1)
        var carried = 0.0
        for i in path.indices.dropFirst() {
            var a = path[i - 1]
            let b = path[i]
            var segment = distance(a, b)
            while segment != 0, carried + segment >= step, out.count < n {
                let t = (step - carried) / segment
                a = SwipePoint(x: a.x + t * (b.x - a.x), y: a.y + t * (b.y - a.y))
                out.append(a)
                segment = distance(a, b)
                carried = 0
            }
            carried += segment
        }
        while out.count < n { out.append(path[path.count - 1]) }
        return out
    }
}
