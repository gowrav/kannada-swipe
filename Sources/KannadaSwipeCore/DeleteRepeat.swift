import Foundation

/// When a held delete key deletes again, and how much, like Apple's keyboard: one character
/// at once, then after a short wait characters at a quickening pace, and after about a second
/// of holding, whole words.
public struct DeleteRepeat {
    public enum Unit: Equatable { case character, word }

    /// Wait after the first delete before repeating starts, in seconds.
    public static let firstDelay = 0.45
    /// Holding this long switches from characters to whole words.
    public static let wordsAfter = 1.1

    public init() {}

    /// How many repeats have happened since the key went down.
    public private(set) var repeats = 0

    /// Call at each repeat, with how long the key has been held.
    /// - Returns: what to delete now, and how long to wait before the next repeat.
    public mutating func next(heldFor held: TimeInterval) -> (unit: Unit, wait: TimeInterval) {
        repeats += 1
        if held >= Self.wordsAfter { return (.word, 0.25) }
        // 0.1 s between characters at first, down to 0.05 s.
        return (.character, max(0.05, 0.1 - 0.01 * Double(repeats - 1)))
    }
}
