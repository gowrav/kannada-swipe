import Foundation

/// Converts between Kannada script and the English letters people type it with.
public enum Transliteration {
    // Capital letters mark sounds that people spell in more than one way. See `options`.
    private static let vowels: [Unicode.Scalar: String] = [
        "ಅ": "a", "ಆ": "A", "ಇ": "i", "ಈ": "I", "ಉ": "u", "ಊ": "U", "ಋ": "ru",
        "ಎ": "e", "ಏ": "e", "ಐ": "ai", "ಒ": "o", "ಓ": "o", "ಔ": "au",
    ]
    private static let vowelSigns: [Unicode.Scalar: String] = [
        "\u{0CBE}": "A", "\u{0CBF}": "i", "\u{0CC0}": "I", "\u{0CC1}": "u", "\u{0CC2}": "U",
        "\u{0CC3}": "ru", "\u{0CC6}": "e", "\u{0CC7}": "e", "\u{0CC8}": "ai",
        "\u{0CCA}": "o", "\u{0CCB}": "o", "\u{0CCC}": "au",
    ]
    private static let consonants: [Unicode.Scalar: String] = [
        "ಕ": "k", "ಖ": "K", "ಗ": "g", "ಘ": "G", "ಙ": "n",
        "ಚ": "ch", "ಛ": "ch", "ಜ": "j", "ಝ": "j", "ಞ": "n",
        "ಟ": "t", "ಠ": "t", "ಡ": "d", "ಢ": "d", "ಣ": "n",
        "ತ": "T", "ಥ": "T", "ದ": "d", "ಧ": "D", "ನ": "n",
        "ಪ": "p", "ಫ": "F", "ಬ": "b", "ಭ": "B", "ಮ": "m",
        "ಯ": "y", "ರ": "r", "ಲ": "l", "ವ": "v", "ಶ": "S", "ಷ": "S", "ಸ": "s", "ಹ": "h", "ಳ": "l",
    ]
    private static let anusvara: Unicode.Scalar = "\u{0C82}"
    private static let visarga: Unicode.Scalar = "\u{0C83}"
    private static let virama: Unicode.Scalar = "\u{0CCD}"
    private static let labials: Set<Unicode.Scalar> = ["ಪ", "ಬ", "ಮ", "ಭ"]

    /// Each ambiguous sound and the ways people write it, most common first.
    private static let options: [(Character, [String])] = [
        ("A", ["a", "aa"]), ("I", ["i", "ee"]), ("U", ["u", "oo"]), ("T", ["t", "th"]),
        ("D", ["dh", "d"]), ("B", ["bh", "b"]), ("S", ["sh", "s"]), ("K", ["kh", "k"]),
        ("G", ["gh", "g"]), ("F", ["ph", "f"]), ("v", ["v", "w"]),
    ]

    /// One Kannada word as English letters, with capitals left in for the ambiguous sounds.
    static func code(_ word: String) -> String {
        let scalars = Array(word.precomposedStringWithCanonicalMapping.unicodeScalars)
        var out = ""
        for (i, x) in scalars.enumerated() {
            let next: Unicode.Scalar? = i + 1 < scalars.count ? scalars[i + 1] : nil
            if let v = vowels[x] {
                out += v
            } else if let m = vowelSigns[x] {
                out += m
            } else if x == anusvara {
                out += (next == nil || labials.contains(next!)) ? "m" : "n"
            } else if x == visarga {
                out += "ha"
            } else if let c = consonants[x] {
                out += c
                let nextIsSign = next.map { vowelSigns[$0] != nil } ?? false
                if !nextIsSign && next != virama { out += "a" }
            }
        }
        return out
    }

    /// Every English spelling we accept for a Kannada word. The first is the most usual one.
    public static func spellings(of word: String) -> [String] {
        var all = [code(word)]
        for (key, choices) in options where all[0].contains(key) {
            all = all.flatMap { s in choices.map { s.replacingOccurrences(of: String(key), with: $0) } }
        }
        var seen = Set<String>()
        return all.filter { seen.insert($0).inserted }
    }

    /// A smaller set of spellings, for the large word list: the usual spelling, each spelling
    /// that differs from it in one habit (say "aa" for every long a), and the one that differs
    /// in all of them. A long word would otherwise have dozens of combinations.
    static func commonSpellings(of word: String) -> [String] {
        let coded = code(word)
        let present = options.filter { coded.contains($0.0) }
        func render(_ flipped: (Int) -> Bool) -> String {
            var s = coded
            for (i, option) in present.enumerated() {
                s = s.replacingOccurrences(of: String(option.0), with: option.1[flipped(i) ? 1 : 0])
            }
            return s
        }
        var all = [render { _ in false }]
        for i in present.indices { all.append(render { $0 == i }) }
        if present.count > 1 { all.append(render { _ in true }) }
        var seen = Set<String>()
        return all.filter { seen.insert($0).inserted }
    }

    private static let latinConsonants: [(String, String)] = [
        ("ksh", "ಕ್ಷ"), ("kh", "ಖ"), ("gh", "ಘ"), ("ch", "ಚ"), ("jh", "ಝ"), ("th", "ತ"),
        ("dh", "ಧ"), ("ph", "ಫ"), ("bh", "ಭ"), ("sh", "ಶ"),
        ("k", "ಕ"), ("g", "ಗ"), ("c", "ಕ"), ("j", "ಜ"), ("t", "ಟ"), ("d", "ಡ"), ("n", "ನ"),
        ("p", "ಪ"), ("f", "ಫ"), ("b", "ಬ"), ("m", "ಮ"), ("y", "ಯ"), ("r", "ರ"), ("l", "ಲ"),
        ("v", "ವ"), ("w", "ವ"), ("s", "ಸ"), ("h", "ಹ"), ("q", "ಕ"), ("x", "ಕ್ಸ"), ("z", "ಜ"),
    ]
    /// English letters, the standalone vowel, and the sign used after a consonant.
    private static let latinVowels: [(String, String, String)] = [
        ("aa", "ಆ", "\u{0CBE}"), ("ai", "ಐ", "\u{0CC8}"), ("au", "ಔ", "\u{0CCC}"),
        ("ee", "ಈ", "\u{0CC0}"), ("oo", "ಊ", "\u{0CC2}"), ("a", "ಅ", ""), ("i", "ಇ", "\u{0CBF}"),
        ("u", "ಉ", "\u{0CC1}"), ("e", "ಎ", "\u{0CC6}"), ("o", "ಒ", "\u{0CCA}"),
    ]
    private static let afterN: Set<Character> = ["k", "g", "c", "j", "t", "d"]
    private static let afterM: Set<Character> = ["p", "b"]

    /// Rule-based Kannada for letters tapped one at a time. Used for words that are not in the list.
    public static func toKannada(_ latin: String) -> String {
        var rest = Substring(latin)
        var out = ""
        var afterConsonant = false
        while let first = rest.first {
            if let v = latinVowels.first(where: { rest.hasPrefix($0.0) }) {
                out += afterConsonant ? v.2 : v.1
                afterConsonant = false
                rest = rest.dropFirst(v.0.count)
                continue
            }
            if afterConsonant { out.unicodeScalars.append(virama) }
            if !afterConsonant, !out.isEmpty, let second = rest.dropFirst().first,
               (first == "n" && afterN.contains(second)) || (first == "m" && afterM.contains(second)) {
                out.unicodeScalars.append(anusvara)
                rest = rest.dropFirst()
                continue
            }
            guard let c = latinConsonants.first(where: { rest.hasPrefix($0.0) }) else {
                out.append(first)
                afterConsonant = false
                rest = rest.dropFirst()
                continue
            }
            out += c.1
            afterConsonant = true
            rest = rest.dropFirst(c.0.count)
        }
        if afterConsonant { out.unicodeScalars.append(virama) }
        return out
    }
}
