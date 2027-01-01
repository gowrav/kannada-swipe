import UIKit
import KannadaSwipeCore

/// The keyboard. It works fully on the device and never uses the network. Full Access is only
/// used by the optional word count, which is off unless turned on in the app.
final class KeyboardViewController: UIInputViewController, KeyboardViewDelegate {
    private let bar = SuggestionBar()
    private let keyboard = KeyboardView()
    private var session: TypingSession!
    private let usage = UsageCounter()
    private var heightConstraint: NSLayoutConstraint!

    private static let englishKey = "types-english"
    private static let idleMessage = "Slide across the letters of a word"
    private static let noMatchMessage = "No match. Try again, or tap the letters"

    override func viewDidLoad() {
        super.viewDidLoad()

        // Start at once with the small hand-picked list, then swap in the full list,
        // which takes most of a second to prepare.
        let quick = SwipeEngine(vocabulary: .builtIn, learned: LearnedWords.load())
        session = TypingSession(engine: quick, document: ProxyDocument(controller: self))
        session.onLearn = LearnedWords.add
        session.onWordUsed = { [weak self] word, change in self?.countUse(word, change) }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            // A prepared copy is kept from the first start after each install, and read back
            // in a small fraction of the time.
            let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let program = Bundle.main.executableURL.flatMap { try? FileManager.default.attributesOfItem(atPath: $0.path) }
            let stamp = "\(program?[.modificationDate] ?? "") \(program?[.size] ?? "")"
            let full = SwipeEngine.full(savedAt: folder.appendingPathComponent("words.saved"), stamp: stamp,
                                        learned: LearnedWords.load())
            DispatchQueue.main.async { self?.session.engine = full }
        }
        session.typesEnglish = UserDefaults.standard.bool(forKey: Self.englishKey)
        keyboard.english = session.typesEnglish

        bar.onPick = { [weak self] word in
            self?.session.pick(word)
            self?.refresh()
        }
        keyboard.delegate = self
        keyboard.globeButton.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)

        for child in [bar, keyboard] as [UIView] {
            child.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(child)
        }
        heightConstraint = view.heightAnchor.constraint(equalToConstant: 264)
        heightConstraint.priority = UILayoutPriority(999)
        NSLayoutConstraint.activate([
            heightConstraint,
            bar.topAnchor.constraint(equalTo: view.topAnchor),
            bar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bar.heightAnchor.constraint(equalToConstant: 44),
            keyboard.topAnchor.constraint(equalTo: bar.bottomAnchor),
            keyboard.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            keyboard.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            keyboard.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -2),
        ])
        refresh()
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        keyboard.showsGlobe = needsInputModeSwitchKey
        let screen = UIScreen.main.bounds.size
        let rowHeight: CGFloat = screen.width > screen.height ? 40 : 54
        let height = 44 + 4 * rowHeight + 2
        if heightConstraint.constant != height { heightConstraint.constant = height }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // Without Full Access the shared settings and file cannot be reached, so counting stays off.
        usage.active = hasFullAccess && WordUsage.isOn
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        usage.save()
    }

    /// Counts a word for the optional word count, unless the field is one that must be skipped.
    private func countUse(_ word: String, _ change: Int) {
        guard usage.active else { return }
        let proxy = textDocumentProxy
        let contentType = proxy.textContentType.flatMap { $0?.rawValue }
        guard WordUsage.allowsCollection(keyboardType: proxy.keyboardType?.rawValue ?? 0, contentType: contentType) else { return }
        usage.count(word, change)
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        session?.documentChanged()
        refresh()
    }

    override func selectionDidChange(_ textInput: UITextInput?) {
        super.selectionDidChange(textInput)
        session?.documentChanged()
        refresh()
    }

    private func refresh(message: String = KeyboardViewController.idleMessage) {
        bar.show(session.suggestions, highlighted: session.highlighted, message: message)
        capitaliseSentences()
    }

    /// In English, shift comes on by itself at the start of a sentence, as on Apple's keyboard.
    private func capitaliseSentences() {
        guard session.typesEnglish, keyboard.shift != .locked else { return }
        let proxy = textDocumentProxy
        var starts = false
        if proxy.autocapitalizationType ?? .sentences != .none, (proxy.selectedText ?? "").isEmpty {
            let before = proxy.documentContextBeforeInput ?? ""
            let words = before.reversed().drop(while: { $0 == " " })
            starts = before.isEmpty || before.last?.isNewline == true
                || (before.last == " " && (words.first.map { ".?!".contains($0) } ?? true))
        }
        keyboard.shift = starts ? .once : .off
    }

    // MARK: KeyboardViewDelegate

    func keyboardView(_ view: KeyboardView, didPress key: KeyKind) {
        switch key {
        case .letter(let c): session.tap(letter: c)
        case .symbol(let s): session.insertPlain(s)
        case .punctuation(let s): session.punctuation(s)
        case .space: session.space()
        case .delete: session.delete()
        case .enter: session.newline()
        case .language:
            session.typesEnglish.toggle()
            keyboard.english = session.typesEnglish
            if !session.typesEnglish, keyboard.shift == .once { keyboard.shift = .off }
            UserDefaults.standard.set(session.typesEnglish, forKey: Self.englishKey)
        case .page, .globe, .shift: break
        }
        refresh()
    }

    func keyboardViewDeleteWord(_ view: KeyboardView) {
        session.deleteWord()
        refresh()
    }

    func keyboardView(_ view: KeyboardView, didSwipe path: [SwipePoint]) {
        let matched = session.swipe(path: path, capital: view.shift != .off)
        if view.shift == .once { view.shift = .off }
        refresh(message: matched ? Self.idleMessage : Self.noMatchMessage)
    }
}

/// Lets the typing logic talk to whichever app the keyboard is open in.
private final class ProxyDocument: TextDocument {
    private unowned let controller: UIInputViewController

    init(controller: UIInputViewController) { self.controller = controller }

    var textBeforeCursor: String { controller.textDocumentProxy.documentContextBeforeInput ?? "" }
    func insert(_ text: String) { controller.textDocumentProxy.insertText(text) }
    func deleteBackward() { controller.textDocumentProxy.deleteBackward() }
    var selectedText: String? { controller.textDocumentProxy.selectedText }
}

/// Words the user taught the keyboard, kept in the keyboard's own storage on the device.
private enum LearnedWords {
    private static let key = "learned-words"

    static func load() -> [(word: String, spelling: String)] {
        let saved = UserDefaults.standard.array(forKey: key) as? [[String]] ?? []
        return saved.filter { $0.count == 2 }.map { ($0[0], $0[1]) }
    }

    static func add(word: String, spelling: String) {
        var saved = UserDefaults.standard.array(forKey: key) as? [[String]] ?? []
        saved.append([word, spelling])
        UserDefaults.standard.set(saved, forKey: key)
    }
}
