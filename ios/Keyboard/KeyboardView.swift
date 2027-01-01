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
    /// The system's next-keyboard key.
    case globe
}

protocol KeyboardViewDelegate: AnyObject {
    func keyboardView(_ view: KeyboardView, didPress key: KeyKind)
    func keyboardView(_ view: KeyboardView, didSwipe path: [SwipePoint])
}

/// Draws the keys and turns touches into key presses and swipe paths.
final class KeyboardView: UIView {
    weak var delegate: KeyboardViewDelegate?

    /// The globe key is a real button, because the system's keyboard switcher needs one.
    let globeButton = UIButton(type: .system)
    var showsGlobe = true { didSet { if showsGlobe != oldValue { setNeedsLayout() } } }

    private struct Key {
        let kind: KeyKind
        let frame: CGRect
        let cap: UIView
    }

    private var keys: [Key] = []
    private var showingSymbols = false
    private var laidOutFor: (CGSize, Bool, Bool)?
    private let trail = CAShapeLayer()

    // One finger at a time is followed. A second finger finishes the first as a tap.
    private var finger: UITouch?
    private var downKey: Key?
    private var path: [SwipePoint] = []
    private var rawPath: [CGPoint] = []
    private var repeatTimer: Timer?

    private static let keyColor = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.30) : .white }
    private static let specialColor = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.14) : UIColor(red: 0.67, green: 0.70, blue: 0.75, alpha: 1) }
    private static let pressedColor = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.50) : UIColor(red: 0.80, green: 0.82, blue: 0.86, alpha: 1) }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        trail.fillColor = nil
        trail.strokeColor = UIColor.systemOrange.withAlphaComponent(0.7).cgColor
        trail.lineWidth = 7
        trail.lineCap = .round
        trail.lineJoin = .round
        trail.zPosition = 10
        layer.addSublayer(trail)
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
            row(2, from: 1.5 * u, width: 1.4 * u, [.punctuation("."), .punctuation(","), .punctuation("?"), .punctuation("!"), .symbol("'")])
        } else {
            for (i, letters) in KeyGrid.rows.enumerated() {
                row(i, from: CGFloat(KeyGrid.rowInsets[i]) * u, width: u, letters.map { .letter($0) })
            }
        }
        addKey(.page, CGRect(x: 0, y: 2 * h, width: 1.5 * u, height: h))
        addKey(.delete, CGRect(x: 8.5 * u, y: 2 * h, width: 1.5 * u, height: h))

        var x: CGFloat = 0
        if showsGlobe {
            addKey(.globe, CGRect(x: 0, y: 3 * h, width: 1.25 * u, height: h))
            x = 1.25 * u
        }
        addKey(.punctuation(","), CGRect(x: x, y: 3 * h, width: 1.25 * u, height: h))
        x += 1.25 * u
        addKey(.space, CGRect(x: x, y: 3 * h, width: 6.5 * u - x, height: h))
        addKey(.punctuation("."), CGRect(x: 6.5 * u, y: 3 * h, width: 1.25 * u, height: h))
        addKey(.enter, CGRect(x: 7.75 * u, y: 3 * h, width: 2.25 * u, height: h))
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

        if kind == .globe {
            globeButton.frame = cap.frame
            addSubview(globeButton)
        } else if let symbol = symbolName(kind) {
            let image = UIImageView(image: UIImage(systemName: symbol))
            image.tintColor = .label
            image.contentMode = .center
            image.frame = cap.bounds
            cap.addSubview(image)
        } else {
            let label = UILabel(frame: cap.bounds)
            label.textAlignment = .center
            label.textColor = .label
            label.adjustsFontSizeToFitWidth = true
            switch kind {
            case .letter(let c): label.text = String(c); label.font = .systemFont(ofSize: 23)
            case .symbol(let s), .punctuation(let s): label.text = s; label.font = .systemFont(ofSize: 21)
            case .space: label.text = "ಕನ್ನಡ"; label.font = .systemFont(ofSize: 16)
            case .page: label.text = showingSymbols ? "abc" : "123"; label.font = .systemFont(ofSize: 16)
            default: break
            }
            cap.addSubview(label)
        }
        cap.isAccessibilityElement = true
        cap.accessibilityTraits = .keyboardKey
        cap.accessibilityLabel = spokenName(kind)
        keys.append(Key(kind: kind, frame: frame, cap: cap))
    }

    private func symbolName(_ kind: KeyKind) -> String? {
        switch kind {
        case .delete: return "delete.left"
        case .enter: return "return"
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
        }
    }

    private func restingColor(_ kind: KeyKind) -> UIColor {
        switch kind {
        case .letter, .symbol, .punctuation, .space: return Self.keyColor
        default: return Self.specialColor
        }
    }

    // MARK: Touches

    private func key(at point: CGPoint) -> Key? {
        if let hit = keys.first(where: { $0.frame.contains(point) }) { return hit }
        // In the gaps beside the shorter rows, take the nearest key.
        return keys.min { distance($0.frame, point) < distance($1.frame, point) }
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
            guard SwipeEngine.length(path) <= 0.75 else { return }
            finish(cancelled: false)
        }
        let point = touch.location(in: self)
        guard let key = key(at: point) else { return }
        finger = touch
        downKey = key
        path = [swipePoint(point)]
        rawPath = [point]
        key.cap.backgroundColor = Self.pressedColor
        if key.kind == .delete {
            delegate?.keyboardView(self, didPress: .delete)
            repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { [weak self] _ in
                self?.repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
                    guard let self else { return }
                    self.delegate?.keyboardView(self, didPress: .delete)
                }
            }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let finger, touches.contains(finger), isLetterDown else { return }
        for touch in event?.coalescedTouches(for: finger) ?? [finger] {
            let point = touch.location(in: self)
            path.append(swipePoint(point))
            rawPath.append(point)
        }
        if SwipeEngine.length(path) > 0.6 {
            let line = UIBezierPath()
            line.move(to: rawPath[0])
            rawPath.dropFirst().forEach(line.addLine(to:))
            trail.path = line.cgPath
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
        let swipePath = path
        key.cap.backgroundColor = restingColor(key.kind)
        finger = nil
        downKey = nil
        path = []
        rawPath = []
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
            if self?.finger == nil { self?.trail.path = nil }
        }
        guard !cancelled else { return }

        if case .letter = key.kind, SwipeEngine.length(swipePath) > 0.75 {
            delegate?.keyboardView(self, didSwipe: swipePath)
            return
        }
        switch key.kind {
        case .delete, .globe:
            break
        case .page:
            showingSymbols.toggle()
            setNeedsLayout()
        default:
            delegate?.keyboardView(self, didPress: key.kind)
        }
    }
}
