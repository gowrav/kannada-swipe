import Foundation
import KannadaSwipeCore

/// The keyboard's side of the optional word count (see `WordUsage`). It only counts while the
/// person has turned counting on in the app and allowed Full Access, which iOS requires before
/// a keyboard can share a file with its app. Counts wait in memory and are added to the shared
/// file when the keyboard closes, or every 20 words. Nothing leaves the phone.
final class UsageCounter {
    /// Checked each time the keyboard opens.
    var active = false {
        didSet { if !active { pending = [:] } }
    }

    private var pending: [String: Int] = [:]
    private var waiting = 0
    private var last: String?

    /// - Parameter change: 1 when a word goes in, -1 when the keyboard takes it back, for
    ///   example when delete right after a swipe removes it or another suggestion replaces it.
    func count(_ word: String, _ change: Int) {
        guard active, WordUsage.isCollectable(word) else { return }
        pending[word, default: 0] += change
        last = change > 0 ? word : nil
        waiting += 1
        if waiting >= 20 { save(keepingLast: true) }
    }

    /// - Parameter keepingLast: keep the newest word in memory, as it may still be taken back.
    func save(keepingLast: Bool = false) {
        var counts = pending.filter { $0.value > 0 }
        pending = [:]
        waiting = 0
        if keepingLast, let last, let kept = counts.removeValue(forKey: last) {
            pending[last] = kept
        }
        guard active, !counts.isEmpty, let store = WordUsage.sharedStore else { return }
        DispatchQueue.global(qos: .utility).async { store.add(counts) }
    }
}
