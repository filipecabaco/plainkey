import UIKit

// A finger sliding over the letters types a word, or moves the cursor.
extension KeyboardViewController {
    func letterKey(at point: CGPoint) -> KeyButton? {
        let point = view.convert(point, to: keyArea)
        guard keyArea.point(inside: point, with: nil), let key = keyArea.key(at: point), key.letter != nil else { return nil }
        return key
    }

    /// Near the edges of a letter, the word so far has a say.
    func chooseKey(_ nearest: KeyButton, at point: CGPoint) -> KeyButton {
        guard let letter = nearest.letter, isWriting, let words, !UIAccessibility.isVoiceOverRunning else { return nearest }
        let letters = keys.compactMap { b in b.letter.map { (letter: $0, frame: b.convert(b.bounds, to: keyArea)) } }
        // The key still down is typed as soon as this one is.
        let typed = (lastSwipe == nil ? partialWord : "") + (pressedKey?.letter.map { String(UnicodeScalar($0)) } ?? "")
        let chosen = TouchModel.letter(at: point, nearest: letter, keys: letters, chances: words.nextLetters(after: typed, in: languageContext()))
        return keys.first { $0.letter == chosen } ?? nearest
    }

    /// Words only make sense in text; email and URL fields need exact letters.
    var canSwipe: Bool {
        // The panels' search has no cursor to move.
        if swipeMovesCursor { return !isSearching && !UIAccessibility.isVoiceOverRunning }
        return words?.canSwipe == true && (fieldContext == .text || isSearching) && !UIAccessibility.isVoiceOverRunning
    }

    @objc func handleSwipe(_ recognizer: SwipeRecognizer) {
        if swipeMovesCursor {
            swipeCursor(recognizer)
            return
        }
        switch recognizer.state {
        case .began, .changed:
            callout.removeFromSuperview()
            if swipeTrail.superlayer == nil { view.layer.addSublayer(swipeTrail) }
            swipeTrail.draw(recognizer.path, color: KeyboardTheme.trail.resolvedColor(with: traitCollection))
        case .ended:
            swipeTrail.removeFromSuperlayer()
            typeSwipe(recognizer.path)
        default:
            swipeTrail.removeFromSuperlayer()
        }
    }

    private func swipeCursor(_ recognizer: SwipeRecognizer) {
        guard let first = recognizer.path.first, let last = recognizer.path.last else { return }
        switch recognizer.state {
        case .began:
            callout.removeFromSuperview()
            isTrackpad = true
            swipeCursorX = last.x
            swipeHasMoved = false
        case .changed:
            let x = moveCursor(from: swipeCursorX ?? last.x, to: last.x)
            if x != swipeCursorX { swipeHasMoved = true }
            swipeCursorX = x
        default:
            if recognizer.state == .ended, moveCursor(from: swipeCursorX ?? first.x, to: last.x) == swipeCursorX, !swipeHasMoved {
                // A tap that slipped.
                if let start = letterKey(at: first) { press(start.key) }
            }
            swipeCursorX = nil
            isTrackpad = false
            syncWithText()
        }
    }

    /// A character for every few points. Returns the position used up so far.
    func moveCursor(from lastX: CGFloat, to x: CGFloat) -> CGFloat {
        let steps = ((x - lastX) / 8).rounded(.towardZero)
        guard steps != 0 else { return lastX }
        lastSwipe = nil
        lastCorrection = nil
        hasAutomaticSpace = false
        proxy.adjustTextPosition(byCharacterOffset: Int(steps))
        return lastX + steps * 8
    }

    private func typeSwipe(_ path: [CGPoint]) {
        guard let lists = words, let first = path.first, let start = letterKey(at: first) else { return }
        var centers: [Character: CGPoint] = [:]
        for b in keys where b.letter != nil {
            centers[b.key.first!] = b.convert(CGPoint(x: b.bounds.midX, y: b.bounds.midY), to: view)
        }
        // The user's own words rank like fairly common ones.
        let context = languageContext()
        let sources = lists.swipeSources(in: context) + [(Lexicon(words: learned.words.map(\.word)), 0.25)]
        let decoder = SwipeDecoder(sources: sources, keyCenters: centers, keyWidth: start.bounds.width, previous: context.previous)
        // A slide shorter than a key and a half was a tap that slipped.
        let isSlip = SwipeDecoder.length(path) < 1.2 * start.bounds.width
        let words = (isSlip ? [] : decoder.words(for: path)).map { word in
            shift == .locked ? word.uppercased() : shift == .on ? word.prefix(1).uppercased() + word.dropFirst() : word
        }
        guard let word = words.first else {
            press(start.key)
            return
        }
        // After a swipe the proxy may not show that word yet, but it needs a space.
        let needsSpace = lastSwipe != nil || textBefore.last.map { $0.isLetter || $0.isNumber || ".,!?;:)".contains($0) } == true
        noteSwipe()
        edit {
            lastCharacterTyped = Date()
            $0.insertText((needsSpace ? " " : "") + word)
        }
        lastSwipe = (word, Array(words.dropFirst()))
        refreshBar()
    }
}
