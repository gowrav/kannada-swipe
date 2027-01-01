import Foundation

/// The optional count of the Kannada words someone uses, which they can share to help improve
/// the word list. Off unless they turn it on in the app.
///
/// Only a number per word is kept: no sentences, no word order or pairs, no times, and nothing
/// that identifies the phone or the person. Nothing is sent anywhere; the app shows the list
/// and the person decides whether to share it and where.
public enum WordUsage {
    /// A word must be used this often to be included in the shared file.
    public static let minimumToShare = 3

    /// The App Group the keyboard and the app share. It must match the entitlements in
    /// ios/project.yml; change both if you change the bundle identifiers.
    public static let appGroup = "group.org.kannadaswipe.app"
    /// The on or off switch, in the shared settings. Off when missing.
    public static let settingKey = "count-word-usage"
    public static var sharedSettings: UserDefaults? { UserDefaults(suiteName: appGroup) }
    /// Nil when the build has no App Group, for example when signing could not provide one.
    public static var sharedStore: WordUsageStore? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
            .map { WordUsageStore(url: $0.appendingPathComponent("word-usage.tsv")) }
    }
    public static var isOn: Bool { sharedSettings?.bool(forKey: settingKey) ?? false }

    /// Only whole Kannada words are counted. Anything with a digit, a Latin letter or any
    /// other character is skipped, so numbers, codes, names typed in English and English
    /// words are never kept.
    public static func isCollectable(_ word: String) -> Bool {
        var letters = 0
        for scalar in word.unicodeScalars {
            switch scalar.value {
            case 0x0CE6...0x0CEF: return false // Kannada digits
            case 0x0C85...0x0CB9, 0x0CDE, 0x0CE0, 0x0CE1: letters += 1
            case 0x0C80...0x0CFF, 0x200C, 0x200D: continue // signs, and the joiners some apps add
            default: return false
            }
        }
        return letters > 0
    }

    /// Keyboard types for numbers, phone numbers, web addresses, email and search or address
    /// bars. These are `UIKeyboardType` raw values, so the rule can be tested off the phone.
    static let skippedKeyboardTypes: Set<Int> = [2, 3, 4, 5, 6, 7, 8, 10, 11]
    /// `UITextContentType` raw values for web addresses, email, phone numbers, one-time codes,
    /// user names and passwords. Card details (`cc-` ...) are skipped too.
    static let skippedContentTypes: Set<String> = [
        "url", "email", "tel", "one-time-code", "username", "password", "new-password",
    ]

    /// Whether words typed into a field with these traits may be counted. iOS already keeps
    /// other keyboards out of password fields; this also skips the fields above.
    /// - Parameters:
    ///   - keyboardType: the field's `UIKeyboardType` raw value.
    ///   - contentType: the field's `UITextContentType` raw value, if it has one.
    public static func allowsCollection(keyboardType: Int, contentType: String?) -> Bool {
        if skippedKeyboardTypes.contains(keyboardType) { return false }
        if let type = contentType, skippedContentTypes.contains(type) || type.hasPrefix("cc-") { return false }
        return true
    }

    /// The file to share: one `word<TAB>count` line per word used at least `minimumToShare`
    /// times, most used first. `tools/merge-contributions.py` reads it.
    public static func export(_ counts: [String: Int]) -> String {
        counts.filter { $0.value >= minimumToShare && isCollectable($0.key) }
            .sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .map { "\($0.key)\t\($0.value)\n" }
            .joined()
    }
}

/// The word counts on the phone, in one small file shared by the keyboard and the app.
/// Both read and write it through a file coordinator, so neither loses the other's changes.
public final class WordUsageStore {
    public let url: URL

    public init(url: URL) { self.url = url }

    public func load() -> [String: Int] {
        var out: [String: Int] = [:]
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: nil) { url in
            out = Self.read(url)
        }
        return out
    }

    /// Adds counts, skipping anything that is not a whole Kannada word.
    public func add(_ counts: [String: Int]) {
        let kept = counts.filter { $0.value > 0 && WordUsage.isCollectable($0.key) }
        guard !kept.isEmpty else { return }
        change { $0.merge(kept, uniquingKeysWith: +) }
    }

    public func remove(_ words: [String]) {
        change { counts in words.forEach { counts[$0] = nil } }
    }

    /// Deletes every count.
    public func clear() {
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forDeleting, error: nil) { url in
            try? FileManager.default.removeItem(at: url)
        }
    }

    private func change(_ edit: (inout [String: Int]) -> Void) {
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forMerging, error: nil) { url in
            var counts = Self.read(url)
            edit(&counts)
            let text = counts.sorted { $0.key < $1.key }.map { "\($0.key)\t\($0.value)\n" }.joined()
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? Data(text.utf8).write(to: url, options: .atomic)
        }
    }

    private static func read(_ url: URL) -> [String: Int] {
        guard let data = try? Data(contentsOf: url) else { return [:] }
        var out: [String: Int] = [:]
        String(decoding: data, as: UTF8.self).enumerateLines { line, _ in
            let parts = line.split(separator: "\t")
            if parts.count == 2, let count = Int(parts[1]), count > 0 { out[String(parts[0])] = count }
        }
        return out
    }
}
