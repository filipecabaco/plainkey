import UIKit

/// One key. An empty identifier makes an invisible spacer.
final class KeyButton: UIButton {
    let key: String
    /// The letter it types, if it is one of a–z.
    let letter: UInt8?
    /// Already typed because another key went down before this one came up.
    var isSpent = false

    var fill: UIColor { didSet { updateFill() } }
    /// Only the shape of the key, while the keyboard is a trackpad.
    var isBlank = false {
        didSet {
            updateLabel()
            updateFill()
        }
    }

    init(key: String) {
        self.key = key
        letter = key.utf8.count == 1 ? key.utf8.first.flatMap { (97...122).contains($0) ? $0 : nil } : nil
        fill = KeyboardTheme.isFunction(key) ? KeyboardTheme.keyFunction : KeyboardTheme.key
        super.init(frame: .zero)
        guard !key.isEmpty else {
            alpha = 0
            isUserInteractionEnabled = false
            isAccessibilityElement = false
            return
        }
        accessibilityLabel = KeyboardTheme.spokenName(for: key)
        accessibilityTraits = .keyboardKey
        layer.cornerRadius = KeyboardTheme.keyCornerRadius
        layer.cornerCurve = .continuous
        tintColor = .label
        setTitleColor(.label, for: .normal)
        titleLabel?.adjustsFontSizeToFitWidth = true
        titleLabel?.minimumScaleFactor = 0.6
        if let symbol = KeyboardTheme.symbolName(for: key) {
            setSymbol(symbol)
        } else if key != "␣" {
            // Some Markdown types a space after it.
            show(key.trimmingCharacters(in: .whitespaces))
        }
        updateFill()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private var symbol: String?
    private var lift: CGFloat = 0

    func show(_ title: String, style: KeyboardTheme.KeyStyle? = nil) {
        // Apple's asterisk hangs in the middle of the key, not at its top.
        setTitle(title == "*" ? "∗" : title, for: .normal)
        let style = style ?? .of(title)
        titleLabel?.font = style.font
        lift = style.lift
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        titleLabel?.frame.origin.y -= symbol == nil ? lift : 0
        imageView?.frame.origin.y -= KeyboardTheme.symbolLift(for: key) * KeyboardTheme.size.scale
        updateLabel()
    }

    private func updateLabel() {
        titleLabel?.alpha = isBlank ? 0 : 1
        imageView?.alpha = isBlank ? 0 : 1
    }

    /// Asked after every letter, and rarely different.
    func setSymbol(_ name: String) {
        guard name != symbol else { return }
        symbol = name
        setImage(UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: 19 * KeyboardTheme.size.scale, weight: .regular)), for: .normal)
    }

    override var isHighlighted: Bool { didSet { updateFill() } }

    private func updateFill() {
        backgroundColor = isHighlighted && !isBlank ? KeyboardTheme.keyPressed : fill
    }

    /// The emoji keys' gaps; `KeyArea` looks after the others.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bounds.insetBy(dx: -KeyboardTheme.keySpacing / 2, dy: -5).contains(point)
    }
}

/// A word above the keys. Reused, as the words change with every letter.
final class SuggestionButton: UIButton {
    private let line = UIView()
    private let highlight = UIView()
    private var action: () -> Void = {}

    init() {
        super.init(frame: .zero)
        setTitleColor(.label, for: .normal)
        setTitleColor(.secondaryLabel, for: .highlighted)
        titleLabel?.font = .systemFont(ofSize: 17)
        titleLabel?.adjustsFontSizeToFitWidth = true
        titleLabel?.minimumScaleFactor = 0.7
        line.backgroundColor = .separator
        highlight.backgroundColor = KeyboardTheme.key
        highlight.layer.cornerRadius = KeyboardTheme.keyCornerRadius
        highlight.layer.cornerCurve = .continuous
        for v in [highlight, line] {
            v.isUserInteractionEnabled = false
            insertSubview(v, at: 0)
        }
        addAction(UIAction { [weak self] _ in self?.action() }, for: .touchUpInside)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func show(_ word: String?, divider: Bool, highlighted: Bool, action: @escaping () -> Void) {
        self.action = action
        let size: CGFloat = KeyboardTheme.size == .phone ? 17 : 20
        if titleLabel?.font.pointSize != size { titleLabel?.font = .systemFont(ofSize: size) }
        if title(for: .normal) != word { UIView.performWithoutAnimation { setTitle(word, for: .normal) } }
        isEnabled = word != nil
        isAccessibilityElement = word != nil
        line.isHidden = !divider
        highlight.isHidden = !highlighted
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        line.frame = CGRect(x: 0, y: bounds.midY - 12, width: 1, height: 24)
        highlight.frame = bounds.insetBy(dx: 2, dy: 2.3)
    }
}

/// The rows of keys. It has no dead spots: a touch in a gap or in the margins
/// goes to the nearest key.
final class KeyArea: UIStackView {
    /// Has the last word on which key a touch is for.
    var choose: (KeyButton, CGPoint) -> KeyButton = { key, _ in key }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bounds.insetBy(dx: -KeyboardTheme.sidePadding, dy: -4).contains(point)
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard isUserInteractionEnabled, self.point(inside: point, with: event) else { return nil }
        return key(at: point) ?? super.hitTest(point, with: event)
    }

    /// nil over the emoji.
    func key(at point: CGPoint) -> KeyButton? {
        func distance(_ low: CGFloat, _ x: CGFloat, _ high: CGFloat) -> CGFloat { max(low - x, x - high, 0) }
        let row = arrangedSubviews.min { distance($0.frame.minY, point.y, $0.frame.maxY) < distance($1.frame.minY, point.y, $1.frame.maxY) }
        guard let row = row as? KeyRowView else { return nil }
        let x = point.x - row.frame.minX
        return row.buttons.filter { !$0.key.isEmpty }
            .min { distance($0.frame.minX, x, $0.frame.maxX) < distance($1.frame.minX, x, $1.frame.maxX) }.map { choose($0, point) }
    }
}

/// Lays out one row on the system keyboard's ten-column grid.
final class KeyRowView: UIView {
    let buttons: [KeyButton]

    init(_ buttons: [KeyButton]) {
        self.buttons = buttons
        super.init(frame: .zero)
        buttons.forEach(addSubview)
        if hasEdges, let first = buttons.first, KeyboardTheme.symbolName(for: first.key) == nil {
            first.show(first.key, style: .edge)
        }
        if isNumberPad { buttons.first { $0.key == "␣" }?.setSymbol("space") }
        // Next to the arrows between pages, ABC has a narrow key on iPhone.
        if KeyboardTheme.size == .phone, buttons.contains(where: { $0.key == "‹" }), buttons[0].key == "ABC" { buttons[0].show("ABC", style: .edge) }
    }

    /// Its last row is a grid too, with a space as wide as the digits.
    private var isNumberPad: Bool { buttons.contains { $0.key == "0" } }

    /// Shift and delete, or what stands in for them, around the other keys.
    private var hasEdges: Bool {
        (7...9).contains(buttons.count) && buttons.last?.key == "⌫" && ["⇧", "#+=", "123"].contains(buttons[0].key)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private static func weight(_ key: String) -> CGFloat {
        switch key {
        case "␣": return 5.16
        case "↵": return 2.5
        case ".com": return 1.5
        case "123", "ABC", "☺", "🌐", "{}": return 1.17
        default: return 1
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let gap = KeyboardTheme.keySpacing
        let column = (bounds.width - 9 * gap) / 10
        let gaps = gap * CGFloat(buttons.count - 1)
        let letters = buttons.filter { !KeyboardTheme.isFunction($0.key) && $0.key != "␣" }.count

        var widths: [CGFloat]
        var x: CGFloat = 0
        if letters == 9 && buttons.count == 9 {
            // a–l: same key width as the row above, centered.
            widths = buttons.map { _ in column }
            x = (bounds.width - 9 * column - gaps) / 2
        } else if hasEdges {
            // Shift, z–m, delete: letters stay on the grid. Fewer keys share
            // the same space.
            let middle = 7 * column + 6 * gap
            let edge = (bounds.width - middle) / 2 - gap
            let inner = CGFloat(buttons.count - 2)
            let width = (middle - (inner - 1) * gap) / inner
            widths = buttons.map { KeyboardTheme.isFunction($0.key) ? edge : width }
        } else {
            // A grid of equal keys unless the row has a space bar.
            let hasSpace = !isNumberPad && buttons.contains { $0.key == "␣" }
            let weights = buttons.map { hasSpace ? Self.weight($0.key) : 1 }
            let unit = (bounds.width - gaps) / weights.reduce(0, +)
            widths = weights.map { $0 * unit }
        }
        for (button, width) in zip(buttons, widths) {
            var frame = CGRect(x: x, y: 0, width: width, height: bounds.height)
            if hasEdges && KeyboardTheme.isFunction(button.key) {
                // Extra gap that sets shift and delete apart from the letters.
                frame.size.width -= gap + 2
                if x > 0 { frame.origin.x += gap + 2 }
            }
            button.frame = frame
            x += width + gap
        }
    }
}
