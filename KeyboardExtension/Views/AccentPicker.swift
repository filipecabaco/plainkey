import UIKit

/// The strip of letters above a held key. Slide to choose, let go to type.
final class AccentPicker: UIView {
    private let options: [UILabel]
    private let cell: CGFloat = 42
    private(set) var selected = 0 { didSet { highlight() } }
    var text: String { options[selected].text ?? "" }
    /// Key centers in the right half open to the left, so index 0 is always
    /// the option over the finger.
    private let opensLeft: Bool

    init(_ letters: [String], above key: CGRect, in container: UIView) {
        opensLeft = key.midX > container.bounds.midX
        options = letters.map { letter in
            let label = UILabel()
            label.text = letter
            label.font = .systemFont(ofSize: 26)
            label.textAlignment = .center
            label.layer.cornerRadius = 8
            label.layer.cornerCurve = .continuous
            label.clipsToBounds = true
            return label
        }
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        backgroundColor = KeyboardTheme.callout
        layer.cornerRadius = 12
        layer.cornerCurve = .continuous
        layer.shadowOpacity = 0.25
        layer.shadowRadius = 5
        layer.shadowOffset = CGSize(width: 0, height: 1)

        let width = cell * CGFloat(letters.count) + 8
        let start = opensLeft ? key.midX + cell / 2 + 4 - width : key.midX - cell / 2 - 4
        let x = min(max(start, 2), container.bounds.width - width - 2)
        frame = CGRect(x: x, y: max(key.minY - 58, 0), width: width, height: 54)
        for (i, label) in options.enumerated() {
            let column = opensLeft ? letters.count - 1 - i : i
            label.frame = CGRect(x: 4 + cell * CGFloat(column), y: 4, width: cell, height: 46)
            addSubview(label)
        }
        highlight()
        container.addSubview(self)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// `x` is in the container's coordinates.
    func moveFinger(to x: CGFloat) {
        let column = min(max(Int(((x - frame.minX - 4) / cell).rounded(.down)), 0), options.count - 1)
        let index = opensLeft ? options.count - 1 - column : column
        if index != selected { selected = index }
    }

    private func highlight() {
        for (i, label) in options.enumerated() {
            label.backgroundColor = i == selected ? .systemBlue : .clear
            label.textColor = i == selected ? .white : .label
        }
    }
}
