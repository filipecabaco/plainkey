import UIKit

// Making the keys, and what fingers do on them: taps, holds and slides.
extension KeyboardViewController {
    func makeRow(_ row: [String]) -> KeyRowView {
        let buttons = row.map(makeKey)
        keys += buttons
        return KeyRowView(buttons)
    }

    func makeKey(_ key: String) -> KeyButton {
        let b = KeyButton(key: key)
        switch key {
        case "🌐":
            // Tap switches keyboard, long press lists them.
            b.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)
        case "⌫":
            b.addAction(UIAction { [weak self] _ in
                self?.finishPressedKey()
                self?.startDeleting()
            }, for: .touchDown)
            b.addAction(UIAction { [weak self] _ in self?.stopDeleting() }, for: [.touchUpInside, .touchUpOutside, .touchCancel])
        case "123" where symbolPage == nil:
            b.addTarget(self, action: #selector(symbolsDown), for: .touchDown)
            b.addTarget(self, action: #selector(symbolsMoved), for: [.touchDragInside, .touchDragOutside])
            b.addTarget(self, action: #selector(symbolsUp), for: [.touchUpInside, .touchUpOutside])
            b.addTarget(self, action: #selector(symbolsCancelled), for: .touchCancel)
        default:
            b.addTarget(self, action: #selector(keyDown), for: .touchDown)
            b.addTarget(self, action: #selector(keyMoved), for: [.touchDragInside, .touchDragOutside])
            b.addTarget(self, action: #selector(keyUp), for: .touchUpInside)
            b.addTarget(self, action: #selector(keyUpOutside), for: .touchUpOutside)
            b.addTarget(self, action: #selector(keyCancelled), for: .touchCancel)
            b.accessibilityCustomActions = Language.accents(of: key, in: languages).map { letter in
                UIAccessibilityCustomAction(name: letter) { [weak self] _ in
                    self?.type(letter)
                    return true
                }
            }
        }
        if key != "🌐" && !key.isEmpty {
            // Silent unless the user has keyboard clicks on in Settings.
            b.addAction(UIAction { _ in UIDevice.current.playInputClick() }, for: .touchDown)
        }
        if key.count == 1 && key != "␣" && !KeyboardTheme.isFunction(key) {
            b.addAction(UIAction { [weak self, weak b] _ in
                guard let self, let b else { return }
                self.showCallout(for: b)
            }, for: .touchDown)
            b.addAction(UIAction { [weak self] _ in self?.callout.removeFromSuperview() },
                        for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit])
        }
        return b
    }

    /// Like iOS: 123 opens at once. Sliding on to a symbol types it and goes
    /// back to the letters; letting go on 123 leaves the symbols open.
    @objc private func symbolsDown(_ b: KeyButton, event: UIEvent) {
        isUntouched = false
        finishPressedKey()
        guard symbolSlide == nil, let start = event.touches(for: b)?.first?.location(in: view) else { return }
        symbolSlide = (b, start, nil)
        symbolPage = 0
        rebuild()
    }

    @objc private func symbolsMoved(_ b: KeyButton, event: UIEvent) {
        guard let slide = symbolSlide, slide.key === b, let point = event.touches(for: b)?.first?.location(in: view) else { return }
        let hasMoved = hypot(point.x - slide.start.x, point.y - slide.start.y) > 20
        let under = hasMoved ? keyArea.key(at: view.convert(point, to: keyArea)) : nil
        let target = under.flatMap { KeyboardTheme.isFunction($0.key) || $0.key == "␣" ? nil : $0 }
        guard target !== slide.target else { return }
        slide.target?.isHighlighted = false
        target?.isHighlighted = true
        callout.removeFromSuperview()
        if let target { showCallout(for: target) }
        symbolSlide?.target = target
    }

    @objc private func symbolsUp(_ b: KeyButton) {
        // VoiceOver sends only this event.
        guard let slide = symbolSlide, slide.key === b else { press(b.key); return }
        endSymbolSlide()
        guard let target = slide.target else { return }
        press(target.key)
        symbolPage = nil
        rebuild()
    }

    @objc private func symbolsCancelled(_ b: KeyButton) {
        if symbolSlide?.key === b { endSymbolSlide() }
    }

    func endSymbolSlide() {
        guard let slide = symbolSlide else { return }
        symbolSlide = nil
        slide.target?.isHighlighted = false
        callout.removeFromSuperview()
        slide.key.superview?.removeFromSuperview()
    }

    @objc private func keyDown(_ b: KeyButton) {
        isUntouched = false
        // Fast typing overlaps: the first key counts once the next goes down,
        // and its finger can no longer start a swipe.
        if pressedKey != nil {
            swipe.stop()
            finishPressedKey()
        }
        b.isSpent = false
        pressedKey = b
        let accents = Language.accents(of: b.key, in: languages)
        guard b.key == "␣" || !accents.isEmpty, !UIAccessibility.isVoiceOverRunning else { return }
        holdTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: false) { [weak self, weak b] _ in
            guard let self, let b, self.pressedKey === b else { return }
            // From here the finger moves the choice, not a swipe.
            self.swipe.stop()
            self.callout.removeFromSuperview()
            let frame = b.convert(b.bounds, to: self.view)
            if b.key == "␣" {
                guard !self.isSearching else { return }
                self.hold = .cursor(lastX: .nan)
                self.isTrackpad = true
            } else {
                self.hold = .accents(AccentPicker(accents.map(self.cased), above: frame, in: self.view))
            }
        }
    }

    @objc private func keyMoved(_ b: KeyButton, event: UIEvent) {
        guard pressedKey === b, let x = event.touches(for: b)?.first?.location(in: view).x else { return }
        switch hold {
        case .accents(let picker): picker.moveFinger(to: x)
        case .cursor(let lastX):
            hold = .cursor(lastX: lastX.isNaN ? x : moveCursor(from: lastX, to: x))
        case nil: break
        }
    }

    @objc private func keyUp(_ b: KeyButton) {
        if b.isSpent { b.isSpent = false; return }
        // VoiceOver sends only this event, without a touch down.
        pressedKey = b
        finishPressedKey()
        b.isSpent = false
    }

    @objc private func keyUpOutside(_ b: KeyButton, event: UIEvent) {
        guard pressedKey === b else { return }
        // Choosing an accent or moving the cursor leaves the key, and a finger
        // often slips a little. Far away, the user changed their mind.
        let end = event.touches(for: b)?.first?.location(in: b) ?? .zero
        if hold != nil || b.bounds.insetBy(dx: -40, dy: -40).contains(end) { finishPressedKey() } else { cancelHold() }
    }

    @objc private func keyCancelled(_ b: KeyButton) {
        if pressedKey === b { cancelHold() }
    }

    private func finishPressedKey() {
        guard let b = pressedKey else { return }
        let hold = hold
        cancelHold()
        b.isSpent = true
        callout.removeFromSuperview()
        switch hold {
        // Punctuation ends the word, as its own key would.
        case .accents(let picker): picker.text.first?.isLetter == true ? type(picker.text) : press(picker.text)
        case .cursor: syncWithText()
        case nil: press(b.key)
        }
    }

    func cancelHold() {
        holdTimer?.invalidate()
        holdTimer = nil
        switch hold {
        case .accents(let picker): picker.removeFromSuperview()
        case .cursor: isTrackpad = false
        // A swipe that moves the cursor cancels its first key, and goes on.
        case nil: break
        }
        hold = nil
        pressedKey = nil
    }

    /// Only where a finger hides the key: iPhone in portrait, as on iOS.
    private func showCallout(for b: KeyButton) {
        guard traitCollection.userInterfaceIdiom == .phone, !isCompactHeight, !isNumberPad, let title = b.title(for: .normal) else { return }
        callout.show(title, above: b.convert(b.bounds, to: view), in: view)
    }
}
