import SwiftUI
import KannadaSwipeCore

@main
struct KannadaSwipeApp: App {
    var body: some Scene {
        WindowGroup { SetupView() }
    }
}

/// The app explains how to turn the keyboard on, gives a place to try it, and holds the
/// optional word count.
struct SetupView: View {
    @State private var text = ""
    @FocusState private var typing: Bool

    private let steps = [
        "Open Settings, then General, then Keyboard, then Keyboards.",
        "Tap Add New Keyboard and choose Kannada Swipe.",
        "Leave Allow Full Access off. The keyboard does not need it; only the optional word count below does.",
        "In any app, hold the globe key and choose Kannada Swipe.",
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section("Turn the keyboard on") {
                    ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                        Label(step, systemImage: "\(index + 1).circle.fill")
                    }
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                }
                Section("Try it here") {
                    TextField("Slide through s-h-u-b-h-a-s-h-a-y-a-g-a-l-u", text: $text, axis: .vertical)
                        .lineLimit(3...8)
                        .font(.title3)
                        .focused($typing)
                }
                Section("How it works") {
                    Text("Slide a finger through the English letters of a Kannada word, then lift. The best guess goes in at once. Tap another suggestion to swap it. Common English words work too.")
                    Text("For a word it does not know, tap the letters one at a time and press space. It remembers the word, so you can swipe it next time.")
                    Text("Everything stays on this iPhone. The keyboard never uses the network.")
                }
                WordCountSection()
            }
            .navigationTitle("Kannada Swipe")
            // For screenshots and testing: launch with -focusTryIt to open the keyboard at once.
            .onAppear { typing = ProcessInfo.processInfo.arguments.contains("-focusTryIt") }
        }
    }
}

/// The optional count of Kannada words used, off unless turned on here.
struct WordCountSection: View {
    @AppStorage(WordUsage.settingKey, store: WordUsage.sharedSettings) private var counting = false

    var body: some View {
        Section {
            if WordUsage.sharedStore == nil {
                Text("Not available in this build: the app and keyboard have no shared storage (App Group).")
                    .foregroundStyle(.secondary)
            } else {
                Toggle("Count the Kannada words I use", isOn: $counting)
                NavigationLink("Counted words") { CountedWordsView() }
            }
        } header: {
            Text("Help improve the word list")
        } footer: {
            VStack(alignment: .leading, spacing: 8) {
                Text("Off unless you turn it on. When on, the keyboard keeps one number for each Kannada word you swipe or type and keep: how many times you used it. That is all. It keeps no sentences, no word order, no times, and nothing about you or this iPhone.")
                Text("It skips anything with digits or English letters, and fields for email, web addresses, numbers, phone numbers, one-time codes, user names and passwords.")
                Text("Nothing is ever sent. The list stays on this iPhone until you share it yourself with the Share button, to wherever you choose. Only words used at least \(WordUsage.minimumToShare) times go in the shared file.")
                Text("For the keyboard to save the counts, also turn on Allow Full Access for Kannada Swipe in Settings, General, Keyboard, Keyboards. iOS only lets a keyboard share a file with its app when that is on. The keyboard still makes no network requests, and works the same with it off; the counting then simply stays off.")
                Text("Turning this off stops counting. The list stays until you clear it.")
            }
        }
    }
}

/// The counted words, most used first, with ways to delete them and to share the list.
struct CountedWordsView: View {
    @State private var counts: [(word: String, count: Int)] = []
    @State private var confirmClear = false
    @State private var file: URL?

    private var store: WordUsageStore? { WordUsage.sharedStore }
    private var shareable: Int { counts.filter { $0.count >= WordUsage.minimumToShare }.count }

    var body: some View {
        List {
            Section {
                if counts.isEmpty {
                    Text("No words counted yet.").foregroundStyle(.secondary)
                }
                ForEach(counts, id: \.word) { item in
                    HStack {
                        Text(item.word)
                        Spacer()
                        Text("\(item.count)").foregroundStyle(.secondary).monospacedDigit()
                    }
                }
                .onDelete { rows in
                    store?.remove(rows.map { counts[$0].word })
                    reload()
                }
            } footer: {
                Text("Swipe a word to the left to delete it. \(shareable) of \(counts.count) words are used at least \(WordUsage.minimumToShare) times and would be shared.")
            }
        }
        .navigationTitle("Counted words")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                if let file, shareable > 0 {
                    ShareLink(item: file) { Label("Share", systemImage: "square.and.arrow.up") }
                }
            }
            ToolbarItem(placement: .bottomBar) {
                Button("Clear all", role: .destructive) { confirmClear = true }
                    .disabled(counts.isEmpty)
            }
        }
        .confirmationDialog("Delete every counted word?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Delete all", role: .destructive) {
                store?.clear()
                reload()
            }
        }
        .onAppear(perform: reload)
        .refreshable { reload() }
    }

    private func reload() {
        counts = (store?.load() ?? [:])
            .map { (word: $0.key, count: $0.value) }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.word < $1.word }
        file = exportFile()
    }

    /// The shared file: one word and its count per line, for tools/merge-contributions.py.
    private func exportFile() -> URL? {
        let text = WordUsage.export(Dictionary(uniqueKeysWithValues: counts.map { ($0.word, $0.count) }))
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("kannada-word-counts.tsv")
        return (try? Data(text.utf8).write(to: url, options: .atomic)) == nil ? nil : url
    }
}
