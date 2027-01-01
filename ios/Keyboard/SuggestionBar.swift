import UIKit

/// The strip of word choices above the keys.
final class SuggestionBar: UIView {
    var onPick: ((String) -> Void)?

    private let stack = UIStackView()
    private let hint = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        stack.axis = .horizontal
        stack.distribution = .fillEqually
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        hint.textAlignment = .center
        hint.textColor = .secondaryLabel
        hint.font = .systemFont(ofSize: 15)
        hint.adjustsFontSizeToFitWidth = true
        hint.translatesAutoresizingMaskIntoConstraints = false
        addSubview(hint)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            hint.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            hint.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            hint.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// - Parameters:
    ///   - highlighted: the word already in the text, shown in bold.
    ///   - message: shown when there are no words.
    func show(_ words: [String], highlighted: String?, message: String) {
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        hint.text = message
        hint.isHidden = !words.isEmpty
        for word in words {
            var config = UIButton.Configuration.plain()
            config.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 2, bottom: 0, trailing: 2)
            config.titleLineBreakMode = .byTruncatingTail
            let chosen = word == highlighted
            config.attributedTitle = AttributedString(word, attributes: AttributeContainer([
                .font: UIFont.systemFont(ofSize: 19, weight: chosen ? .bold : .regular),
            ]))
            config.baseForegroundColor = chosen ? .systemOrange : .label
            let button = UIButton(configuration: config, primaryAction: UIAction { [weak self] _ in
                self?.onPick?(word)
            })
            stack.addArrangedSubview(button)
        }
    }
}
