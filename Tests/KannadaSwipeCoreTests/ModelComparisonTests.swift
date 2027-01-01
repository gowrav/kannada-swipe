import XCTest
@testable import KannadaSwipeCore

/// Compares word-list models side by side. Skipped unless run through tools/compare-models.sh,
/// which sets:
///   KN_MODELS  name=folder,name=folder   folders made by tools/mix-model.py
///   KN_TESTS   name=file,name=file       lines of "previous word, word" from text the models have not seen
/// For each model and test it swipes the second word of each pair and reports how many of
/// those words the model knows at all, and how often it guesses right.
final class ModelComparisonTests: XCTestCase {
    /// Memory this process is using, the figure iOS holds a keyboard to.
    static func memoryInUse() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? Double(info.phys_footprint) : 0
    }

    func testCompareModels() throws {
        let env = ProcessInfo.processInfo.environment
        guard let models = env["KN_MODELS"], let tests = env["KN_TESTS"] else {
            throw XCTSkip("set KN_MODELS and KN_TESTS, or run tools/compare-models.sh")
        }
        func named(_ list: String) -> [(name: String, path: String)] {
            list.split(separator: ",").map {
                let parts = $0.split(separator: "=", maxSplits: 1).map(String.init)
                return (parts[0], parts[1])
            }
        }
        let limit = Int(env["KN_PAIRS"] ?? "") ?? 1500
        var sets: [(name: String, pairs: [(previous: String, word: String, spelling: String)])] = []
        for test in named(tests) {
            var pairs: [(String, String, String)] = []
            for line in try String(contentsOfFile: test.path, encoding: .utf8).split(separator: "\n").prefix(limit) {
                let parts = line.split(separator: "\t").map(String.init)
                guard parts.count == 2, let spelling = Transliteration.commonSpellings(of: parts[1]).first,
                      spelling.utf8.count > 1 else { continue }
                pairs.append((parts[0], parts[1], spelling))
            }
            sets.append((test.name, pairs))
        }
        print("COMPARE model | words | pairs | load s | MB | ms a swipe | " + sets.map { "\($0.name): known / first / top 4 / first when sloppy" }.joined(separator: " | "))
        for model in named(models) {
            let started = Date(), before = Self.memoryInUse()
            let engine = SwipeEngine(model: URL(fileURLWithPath: model.path))
            let load = Date().timeIntervalSince(started), memory = Self.memoryInUse() - before
            var random = SyntheticSwipeTests.Random(state: 7)
            let long = SyntheticSwipeTests.sloppySwipe("shubhashayagalu", noise: 0.25, random: &random)
            let timed = Date()
            for _ in 0..<50 { _ = engine.match(path: long) }
            let swipe = Date().timeIntervalSince(timed) / 50 * 1000
            var line = String(format: "COMPARE %@ | %d | %d | %.2f | %.0f | %.1f", model.name, engine.wordCount,
                              engine.pairCount, load, memory / 1_048_576, swipe)
            for set in sets {
                var known = 0, sloppy = 0, first = 0, listed = 0
                for noise in [0.25, 0.4] {
                    var random = SyntheticSwipeTests.Random(state: 5)
                    for pair in set.pairs {
                        let path = SyntheticSwipeTests.sloppySwipe(pair.spelling, noise: noise, random: &random)
                        let got = engine.match(path: path, previous: pair.previous)
                        if noise > 0.3 {
                            if got.first == pair.word { sloppy += 1 }
                        } else {
                            if engine.knows(pair.word) { known += 1 }
                            if got.first == pair.word { first += 1 }
                            if got.contains(pair.word) { listed += 1 }
                        }
                    }
                }
                let n = Double(max(set.pairs.count, 1)) / 100
                line += String(format: " | %.1f / %.1f / %.1f / %.1f", Double(known) / n, Double(first) / n, Double(listed) / n, Double(sloppy) / n)
            }
            print(line)
        }
    }
}
