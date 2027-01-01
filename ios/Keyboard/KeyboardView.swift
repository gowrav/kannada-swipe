import UIKit
import KannadaSwipeCore

enum KeyKind: Equatable {
    case letter(Character)
    /// A digit or symbol, inserted as it is.
    case symbol(String)
    /// Sentence punctuation, which hugs the word before it.
    case punctuation(String)
    case space
    case delete
    case enter
    /// Switches between letters and numbers.
    case page
    /// Capital letters: once, or locked by a double tap.
    case shift
    /// Switches between Kannada and English.
    case language
    /// The system's next-keyboard key.
    case globe
}

protocol KeyboardViewDelegate: AnyObject {
    func keyboardView(_ view: KeyboardView, didPress key: KeyKind)
    func keyboardView(_ view: KeyboardView, didSwipe path: [SwipePoint])
    /// Delete has been held long enough to remove whole words.
    func keyboardViewDeleteWord(_ view: KeyboardView)
}

/// Draws the keys and turns touches into key presses and swipe paths.
final class KeyboardView: UIView {
    weak var delegate: KeyboardViewDelegate?

    /// The globe key is a real button, because the system's keyboard switcher needs one.
    let globeButton = UIButton(type: .system)
    var showsGlobe = true { didSet { if showsGlobe != oldValue { setNeedsLayout() } } }

    enum Shift { case off, once, locked }
    /// Capitals for the next letter or swiped English word, or for all of them when locked.
    var shift = Shift.off { didSet { if shift != oldValue { relabel() } } }
    /// True when the keyboard is switched to English.
    var english = false { didSet { if english != oldValue { relabel() } } }
    private var lastShiftTap: CFTimeInterval = 0

    private struct Key {
        let kind: KeyKind
        let frame: CGRect
        let cap: UIView
        let label: UILabel?
        let image: UIImageView?
    }

    private var keys: [Key] = []
    private var showingSymbols = false
    private var laidOutFor: (CGSize, Bool, Bool)?
    private let trail = SwipeTrail()
    private let preview = KeyPreview()

    // One finger at a time is followed. A second finger finishes the first as a tap.
    private var finger: UITouch?
    private var downKey: Key?
    private var path: [SwipePoint] = []
    /// Length of `path` in key widths, kept as it grows so each move costs the same.
    private var pathLength = 0.0
    private var repeatTimer: Timer?
    private var deleteRepeat = DeleteRepeat()
    private var deleteDown: CFTimeInterval = 0

    private static let keyColor = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.30) : .white }
    private static let specialColor = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.14) : UIColor(red: 0.67, green: 0.70, blue: 0.75, alpha: 1) }
    private static let pressedColor = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.50) : UIColor(red: 0.80, green: 0.82, blue: 0.86, alpha: 1) }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        trail.zPosition = 10
        layer.addSublayer(trail)
        preview.layer.zPosition = 20
        addSubview(preview)
        globeButton.setImage(UIImage(systemName: "globe"), for: .normal)
        globeButton.tintColor = .label
        globeButton.accessibilityLabel = "Next keyboard"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private var unit: CGFloat { bounds.width / 10 }
    private var rowHeight: CGFloat { bounds.height / 4 }

    // MARK: Layout

    override func layoutSubviews() {
        super.layoutSubviews()
        trail.frame = bounds
        bringSubviewToFront(preview)
        if let done = laidOutFor, done == (bounds.size, showingSymbols, showsGlobe) { return }
        laidOutFor = (bounds.size, showingSymbols, showsGlobe)
        rebuild()
    }

    private func rebuild() {
        keys.forEach { $0.cap.removeFromSuperview() }
        keys = []
        globeButton.removeFromSuperview()
        guard bounds.width > 0, bounds.height > 0 else { return }
        let u = unit, h = rowHeight

        func row(_ index: Int, from x: CGFloat, width: CGFloat, _ kinds: [KeyKind]) {
            for (i, kind) in kinds.enumerated() {
                addKey(kind, CGRect(x: x + CGFloat(i) * width, y: CGFloat(index) * h, width: width, height: h))
            }
        }

        if showingSymbols {
            row(0, from: 0, width: u, "1234567890".map { .symbol(String($0)) })
            row(1, from: 0, width: u, ["-", "/", ":", ";", "(", ")", "₹", "&", "@", "\""].map { .symbol($0) })
            row(2, from: 0, width: 1.7 * u, [.punctuation("."), .punctuation(","), .punctuation("?"), .punctuation("!"), .symbol("'")])
        } else {
            for (i, letters) in KeyGrid.rows.enumerated() {
                row(i, from: CGFloat(KeyGrid.rowInsets[i]) * u, width: u, letters.map { .letter($0) })
            }
            addKey(.shift, CGRect(x: 0, y: 2 * h, width: 1.5 * u, height: h))
        }
        addKey(.delete, CGRect(x: 8.5 * u, y: 2 * h, width: 1.5 * u, height: h))

        // Bottom row, left to right. Space takes what the others leave.
        var x: CGFloat = 0
        func next(_ kind: KeyKind, _ width: CGFloat) {
            addKey(kind, CGRect(x: x, y: 3 * h, width: width * u, height: h))
            x += width * u
        }
        next(.page, 1.2)
        next(.language, 1.1)
        if showsGlobe { next(.globe, 1.0) }
        next(.punctuation(","), 0.9)
        next(.space, 10 - x / u - 0.9 - 1.7)
        next(.punctuation("."), 0.9)
        next(.enter, 1.7)
        relabel()
    }

    /// Sets the text and pictures that depend on shift and on the language.
    private func relabel() {
        for key in keys {
            switch key.kind {
            case .letter(let c): key.label?.text = shift == .off ? String(c) : String(c).uppercased()
            case .space: key.label?.text = english ? "English" : "ಕನ್ನಡ"
            case .language: key.label?.text = english ? "ಕ" : "En"
            case .shift:
                let name = shift == .off ? "shift" : shift == .once ? "shift.fill" : "capslock.fill"
                key.image?.image = UIImage(systemName: name)
                key.cap.backgroundColor = shift == .off ? Self.specialColor : Self.keyColor
            default: break
            }
            key.cap.accessibilityLabel = spokenName(key.kind)
        }
    }

    private func addKey(_ kind: KeyKind, _ frame: CGRect) {
        let cap = UIView(frame: frame.insetBy(dx: 3, dy: 5))
        cap.isUserInteractionEnabled = false
        cap.layer.cornerRadius = 5
        cap.layer.shadowColor = UIColor.black.cgColor
        cap.layer.shadowOpacity = 0.25
        cap.layer.shadowRadius = 0
        cap.layer.shadowOffset = CGSize(width: 0, height: 1)
        cap.backgroundColor = restingColor(kind)
        addSubview(cap)

        var label: UILabel?, image: UIImageView?
        if kind == .globe {
            globeButton.frame = cap.frame
            addSubview(globeButton)
        } else if let symbol = symbolName(kind) {
            let picture = UIImageView(image: UIImage(systemName: symbol))
            picture.tintColor = .label
            picture.contentMode = .center
            picture.frame = cap.bounds
            cap.addSubview(picture)
            image = picture
        } else {
            let text = UILabel(frame: cap.bounds)
            text.textAlignment = .center
            text.textColor = .label
            text.adjustsFontSizeToFitWidth = true
            switch kind {
            case .letter(let c): text.text = String(c); text.font = .systemFont(ofSize: 23)
            case .symbol(let s), .punctuation(let s): text.text = s; text.font = .systemFont(ofSize: 21)
            case .space, .language: text.font = .systemFont(ofSize: 16)
            case .page: text.text = showingSymbols ? "abc" : "123"; text.font = .systemFont(ofSize: 16)
            default: break
            }
            cap.addSubview(text)
            label = text
        }
        cap.isAccessibilityElement = true
        cap.accessibilityTraits = .keyboardKey
        cap.accessibilityLabel = spokenName(kind)
        keys.append(Key(kind: kind, frame: frame, cap: cap, label: label, image: image))
    }

    private func symbolName(_ kind: KeyKind) -> String? {
        switch kind {
        case .delete: return "delete.left"
        case .enter: return "return"
        case .shift: return "shift"
        default: return nil
        }
    }

    private func spokenName(_ kind: KeyKind) -> String {
        switch kind {
        case .letter(let c): return String(c)
        case .symbol(let s), .punctuation(let s): return s
        case .space: return "Space"
        case .delete: return "Delete"
        case .enter: return "Return"
        case .page: return showingSymbols ? "Letters" : "Numbers"
        case .globe: return "Next keyboard"
        case .shift: return shift == .locked ? "Caps lock" : "Shift"
        case .language: return english ? "Switch to Kannada" : "Switch to English"
        }
    }

    private func restingColor(_ kind: KeyKind) -> UIColor {
        switch kind {
        case .letter, .symbol, .punctuation, .space: return Self.keyColor
        case .shift: return shift == .off ? Self.specialColor : Self.keyColor
        default: return Self.specialColor
        }
    }

    /// The letter a key types now: a capital while shift is on.
    private func typed(_ c: Character) -> Character {
        shift == .off ? c : Character(String(c).uppercased())
    }

    // MARK: Touches

    private func key(at point: CGPoint) -> Key? {
        if let hit = keys.first(where: { $0.frame.contains(point) }) { return hit }
        // In the gaps beside the shorter rows, take the nearest key.
        return keys.min { distance($0.frame, point) < distance($1.frame, point) }
    }

    /// What the enlarged key above the finger shows. Only for keys that type a character.
    private func previewText(_ kind: KeyKind) -> String? {
        switch kind {
        case .letter(let c): return String(typed(c))
        case .symbol(let s), .punctuation(let s): return s
        default: return nil
        }
    }

    private func distance(_ rect: CGRect, _ p: CGPoint) -> CGFloat {
        let dx = max(rect.minX - p.x, 0, p.x - rect.maxX), dy = max(rect.minY - p.y, 0, p.y - rect.maxY)
        return dx * dx + dy * dy
    }

    /// Screen position to key widths, the unit the recogniser works in.
    private func swipePoint(_ p: CGPoint) -> SwipePoint {
        SwipePoint(x: Double(p.x / unit), y: Double(p.y / rowHeight) * KeyGrid.rowHeight)
    }

    private var isLetterDown: Bool {
        if case .letter = downKey?.kind { return true }
        return false
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        if finger != nil {
            // Fast two-thumb typing: the first key counts as soon as the second goes down.
            guard pathLength <= 0.75 else { return }
            finish(cancelled: false)
        }
        let point = touch.location(in: self)
        guard let key = key(at: point) else { return }
        finger = touch
        downKey = key
        path = [swipePoint(point)]
        pathLength = 0
        // Layers take fixed colours, so this follows light or dark mode at each touch.
        trail.color = UIColor.systemOrange.resolvedColor(with: traitCollection)
        trail.begin(at: point)
        key.cap.backgroundColor = Self.pressedColor
        if let text = previewText(key.kind) {
            preview.show(text, above: key.cap.frame, within: bounds)
        }
        if key.kind == .delete {
            delegate?.keyboardView(self, didPress: .delete)
            deleteRepeat = DeleteRepeat()
            deleteDown = CACurrentMediaTime()
            repeatDelete(after: DeleteRepeat.firstDelay)
        }
    }

    /// While delete is held: characters at a quickening pace, then whole words.
    private func repeatDelete(after wait: TimeInterval) {
        repeatTimer = Timer.scheduledTimer(withTimeInterval: wait, repeats: false) { [weak self] _ in
            guard let self, self.downKey?.kind == .delete else { return }
            let step = self.deleteRepeat.next(heldFor: CACurrentMediaTime() - self.deleteDown)
            switch step.unit {
            case .character: self.delegate?.keyboardView(self, didPress: .delete)
            case .word: self.delegate?.keyboardViewDeleteWord(self)
            }
            self.repeatDelete(after: step.wait)
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let finger, touches.contains(finger), isLetterDown else { return }
        for touch in event?.coalescedTouches(for: finger) ?? [finger] {
            let point = touch.location(in: self)
            let next = swipePoint(point)
            if let last = path.last { pathLength += hypot(next.x - last.x, next.y - last.y) }
            path.append(next)
            trail.add(point, at: touch.timestamp)
        }
        if pathLength > 0.6 {
            // A swipe, not a tap: show the finger's path instead of the key.
            preview.hide()
            trail.show()
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let finger, touches.contains(finger) else { return }
        finish(cancelled: false)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let finger, touches.contains(finger) else { return }
        finish(cancelled: true)
    }

    private func finish(cancelled: Bool) {
        repeatTimer?.invalidate()
        repeatTimer = nil
        guard let key = downKey else { return }
        let swipePath = path, swipeLength = pathLength
        key.cap.backgroundColor = restingColor(key.kind)
        finger = nil
        downKey = nil
        path = []
        pathLength = 0
        preview.hide()
        trail.fadeOut()
        guard !cancelled else { return }

        if case .letter = key.kind, swipeLength > 0.75 {
            delegate?.keyboardView(self, didSwipe: swipePath)
            return
        }
        switch key.kind {
        case .delete, .globe:
            break
        case .page:
            showingSymbols.toggle()
            setNeedsLayout()
        case .shift:
            let now = CACurrentMediaTime()
            if shift == .once, now - lastShiftTap < 0.35 {
                shift = .locked
            } else {
                shift = shift == .off ? .once : .off
            }
            lastShiftTap = now
        case .letter(let c):
            let letter = typed(c)
            if shift == .once { shift = .off }
            delegate?.keyboardView(self, didPress: .letter(letter))
        default:
            delegate?.keyboardView(self, didPress: key.kind)
        }
    }
}

/// The enlarged copy of a key that shows above the finger while it is tapped.
final class KeyPreview: UIView {
    private let label = UILabel()

    private static let fill = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.42, alpha: 1) : .white }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isHidden = true
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        backgroundColor = Self.fill
        layer.cornerRadius = 8
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.3
        layer.shadowRadius = 2
        layer.shadowOffset = CGSize(width: 0, height: 1)
        label.textAlignment = .center
        label.textColor = .label
        label.font = .systemFont(ofSize: 34)
        label.adjustsFontSizeToFitWidth = true
        addSubview(label)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// - Parameters:
    ///   - cap: the key's frame. The preview sits just above it, a little wider.
    ///   - area: the keyboard's bounds. The preview stays inside them sideways, and may rise
    ///     over the suggestion strip above the keys but no further.
    func show(_ text: String, above cap: CGRect, within area: CGRect) {
        let width = max(cap.width + 16, 44), height = max(cap.height + 6, 44)
        let x = min(max(cap.midX - width / 2, area.minX), area.maxX - width)
        let y = max(cap.minY - height - 2, area.minY - 40)
        frame = CGRect(x: x, y: y, width: width, height: height)
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: layer.cornerRadius).cgPath
        label.frame = bounds.insetBy(dx: 2, dy: 2)
        label.text = text
        isHidden = false
    }

    func hide() {
        isHidden = true
    }
}

/// The line the finger leaves while swiping. The newest part is thick and strong and it
/// thins and fades towards the older end, which shortens behind the finger, as on Apple's
/// keyboard. Only the last fraction of a second of points is kept, so drawing costs the same
/// however long the swipe.
final class SwipeTrail: CALayer {
    private static let bands = 6
    /// How long a point stays on screen, in seconds.
    private static let lifetime: CFTimeInterval = 0.4
    private var points: [(point: CGPoint, time: CFTimeInterval)] = []
    private var segments: [CAShapeLayer] = []
    private var ticker: CADisplayLink?
    private var visible = false

    var color: UIColor = .systemOrange {
        didSet { segments.forEach { $0.strokeColor = color.cgColor } }
    }

    override init() {
        super.init()
        for band in 0..<Self.bands {
            let segment = CAShapeLayer()
            segment.fillColor = nil
            segment.strokeColor = color.cgColor
            segment.lineCap = .round
            segment.lineJoin = .round
            // Band 0 is the newest part.
            let fresh = 1 - CGFloat(band) / CGFloat(Self.bands)
            segment.lineWidth = 2 + 5 * fresh
            segment.opacity = Float(0.15 + 0.7 * fresh)
            segments.append(segment)
            addSublayer(segment)
        }
    }

    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// Starts a new trail, hidden until `show()`.
    func begin(at point: CGPoint) {
        stopTicking()
        visible = false
        points = [(point, CACurrentMediaTime())]
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        removeAllAnimations()
        opacity = 1
        segments.forEach { $0.path = nil }
        CATransaction.commit()
    }

    func add(_ point: CGPoint, at time: CFTimeInterval) {
        points.append((point, time))
        if visible { redraw() }
    }

    func show() {
        guard !visible else { return }
        visible = true
        redraw()
        // Keep shortening the tail while the finger rests.
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        ticker = link
    }

    /// Fades the whole line out after the finger lifts.
    func fadeOut() {
        stopTicking()
        guard visible else { return clear() }
        visible = false
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            if self?.visible == false { self?.clear() }
        }
        CATransaction.setAnimationDuration(0.2)
        opacity = 0
        CATransaction.commit()
    }

    @objc private func tick() { redraw() }

    private func stopTicking() {
        ticker?.invalidate()
        ticker = nil
    }

    private func clear() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        segments.forEach { $0.path = nil }
        CATransaction.commit()
    }

    private func redraw() {
        let now = CACurrentMediaTime()
        // Drop old points, but keep the newest two so a resting finger still shows a dot.
        let cut = points.firstIndex { now - $0.time < Self.lifetime } ?? points.count
        points.removeFirst(min(cut, max(points.count - 2, 0)))
        var lines = [UIBezierPath?](repeating: nil, count: Self.bands)
        var previous: CGPoint?
        for p in points {
            let age = (now - p.time) / Self.lifetime * Double(Self.bands)
            let band = min(Self.bands - 1, max(0, Int(age)))
            if lines[band] == nil {
                // Each band starts where the older one ended, so the bands join up.
                lines[band] = UIBezierPath()
                lines[band]?.move(to: previous ?? p.point)
            }
            lines[band]?.addLine(to: p.point)
            previous = p.point
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (segment, line) in zip(segments, lines) { segment.path = line?.cgPath }
        CATransaction.commit()
    }
}
