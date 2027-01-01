import SwiftUI

@main
struct KannadaSwipeApp: App {
    var body: some Scene {
        WindowGroup { SetupView() }
    }
}

/// The app only explains how to turn the keyboard on, and gives a place to try it.
struct SetupView: View {
    @State private var text = ""
    @FocusState private var typing: Bool

    private let steps = [
        "Open Settings, then General, then Keyboard, then Keyboards.",
        "Tap Add New Keyboard and choose Kannada Swipe.",
        "Leave Allow Full Access off. The keyboard does not need it.",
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
            }
            .navigationTitle("Kannada Swipe")
            // For screenshots and testing: launch with -focusTryIt to open the keyboard at once.
            .onAppear { typing = ProcessInfo.processInfo.arguments.contains("-focusTryIt") }
        }
    }
}
