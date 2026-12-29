import UIKit

// What a key does: typing, deleting, shift and return.
extension KeyboardViewController {
    func press(_ key: String) {
        isUntouched = false
        switch key {
        case "⇧": tapShift()
        case "123": symbolPage = 0; rebuild()
        case "#+=": symbolPage = 1; rebuild()
        case "ABC":
            if showsExtraKeys && !showsEmoji {
                // Code keeps its own letters. The others go back to writing.
                if extraTab?.isCode == true { showsCodeLetters = true } else { usesExtraKeys = false }
            }
            symbolPage = nil
            if !isSearching { closeEmoji() }
            rebuild()
        case "{}": showsCodeLetters = false; symbolPage = nil; rebuild()
        case "☺":
            closeEmoji()
            showsEmoji = true
            rebuild()
        case "‹": turnPage(by: -1); rebuild()
        case "›": turnPage(by: 1); rebuild()
        case "↵" where isSearching:
            if let first = emojiGrid?.sections.first?.emoji.first { typeEmoji(first) }
        case "↵": endWord(with: "\n")
        case "␣":
            typeSpace()
            // Like iOS: a space after symbols goes back to letters.
            if symbolPage != nil && (!showsEmoji || isSearching) { symbolPage = nil; rebuild() }
        case ".", ",", "!", "?", ";", ":", ")":
            if isTypingText { endWord(with: key) } else { type(key) }
        default:
            type(cased(key))
            // Like iOS: an apostrophe goes straight back to letters.
            if key == "'" && symbolPage != nil && !usesExtraKeys { symbolPage = nil; rebuild() }
        }
    }

    func type(_ text: String) {
        // Like iOS: a letter tapped after a swiped word starts the next word.
        let space = lastSwipe != nil && text.first?.isLetter == true ? " " : ""
        if !space.isEmpty { noteSwipe() }
        edit {
            lastCharacterTyped = Date()
            $0.insertText(space + text)
        }
    }

    /// Runs an edit, then updates shift and suggestions. Keys change in place:
    /// rebuilding them on each press would cancel touches already down on
    /// other keys during fast typing.
    func edit(_ change: (UIKeyInput) -> Void) {
        isUntouched = false
        lastCharacterTyped = .distantPast
        lastSpaceTap = .distantPast
        lastSwipe = nil
        lastCorrection = nil
        hasAutomaticSpace = false
        // Before the edit, because textDidChange may arrive during it.
        if shift != .locked { setShift(.off) }
        change(target)
        scheduleSync()
    }

    /// The proxy can take a moment to reflect an edit, and reports it back too.
    /// Once for both, and after the letter is on screen.
    func scheduleSync() {
        pendingSync?.cancel()
        let sync = DispatchWorkItem { [weak self] in self?.syncWithText() }
        pendingSync = sync
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03, execute: sync)
    }

    /// Only ever turns shift on, so it can't undo a shift just tapped.
    func syncWithText() {
        guard renderedContext != nil else { return }
        settleOpening()
        if shift == .off && wantsCapital { setShift(.on) }
        // The cursor moved away from the swiped word.
        if let word = lastSwipe?.word, Date().timeIntervalSince(lastCharacterTyped) > 0.3, !textBefore.hasSuffix(word) { lastSwipe = nil }
        refreshBar()
    }

    func startDeleting() {
        stopDeleting()
        if let last = lastCorrection, textBefore.hasSuffix(last.inserted) {
            // Without the space or punctuation that ended it.
            let word = last.inserted.dropLast()
            note(String(word), after: textBefore.dropLast(last.inserted.count), undo: true)
            keep(last.typed)
            edit { target in
                for _ in 0..<last.inserted.count { target.deleteBackward() }
                target.insertText(last.typed)
            }
            return
        }
        // Like iOS: the first delete after a swipe takes the whole word.
        let count = lastSwipe?.word.count ?? 1
        edit { target in for _ in 0..<count { target.deleteBackward() } }
        deleteTimer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { [weak self] _ in
            var ticks = 0
            self?.deleteTimer = Timer.scheduledTimer(withTimeInterval: 0.09, repeats: true) { [weak self] _ in
                guard let self else { return }
                ticks += 1
                // Like iOS: whole words after a while.
                if ticks <= 18 {
                    self.edit { $0.deleteBackward() }
                } else if ticks % 3 == 0 {
                    let tail = self.textBefore.reversed()
                    let spaces = tail.prefix { $0.isWhitespace }.count
                    let letters = tail.dropFirst(spaces).prefix { !$0.isWhitespace }.count
                    self.edit { target in for _ in 0..<max(spaces + letters, 1) { target.deleteBackward() } }
                }
            }
        }
    }

    func stopDeleting() {
        deleteTimer?.invalidate()
        deleteTimer = nil
    }

    private func typeSpace() {
        let before = textBefore
        if isTypingText, hasAutomaticSpace, before.last == " " {
            // The suggestion already added it.
            hasAutomaticSpace = false
        } else if isTypingText, Date().timeIntervalSince(lastSpaceTap) < 0.7, before.last == " ",
                  let previous = before.dropLast().last, previous.isLetter || previous.isNumber || ")\"”".contains(previous) {
            edit { $0.deleteBackward(); $0.insertText(". ") }
        } else {
            endWord(with: " ")
            lastSpaceTap = Date()
        }
    }

    /// Tap toggles, double tap locks.
    private func tapShift() {
        let isDoubleTap = Date().timeIntervalSince(lastShiftTap) < 0.35
        lastShiftTap = Date()
        if isDoubleTap && shift != .locked {
            setShift(.locked)
        } else {
            setShift(shift == .off ? .on : .off)
        }
    }

    private func setShift(_ new: Shift) {
        guard new != shift else { return }
        shift = new
        updateShiftedKeys()
    }

    func updateShiftedKeys() {
        for b in keys {
            if b.key == "⇧" {
                b.setSymbol(shift == .off ? "shift" : shift == .on ? "shift.fill" : "capslock.fill")
                b.accessibilityValue = shift == .off ? nil : shift == .on ? "On" : "Caps lock"
            } else if b.key.count == 1, b.key.first?.isLetter == true {
                b.show(cased(b.key))
            }
        }
    }

    /// Shift applies to single letters (accented too), not to the extra keys.
    func cased(_ key: String) -> String {
        shift != .off && key.count == 1 && !showsExtraKeys ? key.uppercased() : key
    }

    func updateReturnKey() {
        guard let b = keys.first(where: { $0.key == "↵" }) else { return }
        let (symbol, name): (String, String)
        switch isSearching ? .default : proxy.returnKeyType {
        case .go: (symbol, name) = ("arrow.right", "Go")
        case .next: (symbol, name) = ("arrow.right", "Next")
        case .continue: (symbol, name) = ("arrow.right", "Continue")
        case .search, .google, .yahoo: (symbol, name) = ("magnifyingglass", "Search")
        case .send: (symbol, name) = ("arrow.up", "Send")
        case .done: (symbol, name) = ("checkmark", "Done")
        default: (symbol, name) = ("return", "Return")
        }
        let isAction = symbol != "return"
        b.setSymbol(symbol)
        b.accessibilityLabel = name
        b.fill = isAction ? .systemBlue : KeyboardTheme.keyFunction
        b.tintColor = isAction ? .white : .label
    }

    /// Whether the field asks for a capital at the cursor.
    var wantsCapital: Bool {
        guard capitalizes, isTypingText else { return false }
        let before = textBefore
        switch proxy.autocapitalizationType {
        case .allCharacters: return true
        // Right after a letter the proxy may still report the text without it,
        // which would capitalize the second letter too.
        case _ where Date().timeIntervalSince(lastCharacterTyped) < 0.3: return false
        case .words: return before.last?.isWhitespace ?? true
        case .sentences: return startsSentence(after: before[...])
        default: return false
        }
    }
}
