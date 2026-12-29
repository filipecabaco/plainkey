import UIKit

/// Follows a finger that starts on a letter key and slides off it. Taps,
/// and touches that start on other keys, are left to the keys themselves.
final class SwipeRecognizer: UIGestureRecognizer {
    /// Frame of the letter key at a point in `view`, if there is one.
    var letterFrame: (CGPoint) -> CGRect? = { _ in nil }
    private(set) var path: [CGPoint] = []
    private var tracked: UITouch?
    private var startFrame = CGRect.zero

    override init(target: Any?, action: Selector?) {
        super.init(target: target, action: action)
        // Taps must reach the keys at once; only a real swipe cancels them.
        delaysTouchesEnded = false
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        for touch in touches {
            let point = touch.location(in: view)
            if tracked == nil, let frame = letterFrame(point) {
                tracked = touch
                startFrame = frame
                path = [point]
            } else {
                ignore(touch, for: event)
            }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let tracked, touches.contains(tracked) else { return }
        record(tracked, event)
        if state != .possible {
            state = .changed
        } else if hasLeftStart {
            state = .began
        }
    }

    private func record(_ touch: UITouch, _ event: UIEvent) {
        for touch in event.coalescedTouches(for: touch) ?? [touch] { path.append(touch.location(in: view)) }
    }

    /// Well clear of the first key, so a sloppy tap stays a tap.
    private var hasLeftStart: Bool {
        let area = startFrame.insetBy(dx: -startFrame.width * 0.3, dy: -startFrame.width * 0.3)
        return path.contains { !area.contains($0) }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let tracked, touches.contains(tracked) else { return }
        record(tracked, event)
        // After a stall the whole swipe can arrive with the finger already up.
        state = state == .possible && !hasLeftStart ? .failed : .ended
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let tracked, touches.contains(tracked) else { return }
        state = state == .possible ? .failed : .cancelled
    }

    /// The finger that is down can no longer swipe.
    func stop() {
        isEnabled = false
        isEnabled = true
    }

    override func reset() {
        super.reset()
        tracked = nil
        path = []
    }
}

/// The line drawn behind a swiping finger.
final class SwipeTrail: CAShapeLayer {
    override init() {
        super.init()
        fillColor = nil
        lineWidth = 6
        lineCap = .round
        lineJoin = .round
    }

    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func draw(_ points: [CGPoint], color: UIColor) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let line = CGMutablePath()
        line.addLines(between: Array(points.suffix(40)))
        path = line
        strokeColor = color.cgColor
        CATransaction.commit()
    }
}

/// The enlarged letter above a pressed key.
final class KeyCallout: UIView {
    private let label = UILabel()

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        backgroundColor = KeyboardTheme.callout
        layer.cornerRadius = 10
        layer.cornerCurve = .continuous
        layer.shadowOpacity = 0.25
        layer.shadowRadius = 5
        layer.shadowOffset = CGSize(width: 0, height: 1)
        label.font = .systemFont(ofSize: 34)
        label.textAlignment = .center
        addSubview(label)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func show(_ title: String, above key: CGRect, in container: UIView) {
        label.text = title
        let width = max(key.width + 20, 52)
        let x = min(max(key.midX - width / 2, 2), container.bounds.width - width - 2)
        // The top row has less room; nothing can draw above the keyboard.
        let y = max(key.minY - 58, 0)
        frame = CGRect(x: x, y: y, width: width, height: 54)
        label.frame = bounds
        // Without it the shadow is worked out from the pixels on every tap.
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: layer.cornerRadius).cgPath
        container.addSubview(self)
    }
}
