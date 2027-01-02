import UIKit

// The bar's words, correcting the one at the cursor, and learning from both.
extension KeyboardViewController {
    /// The word being typed: the letters and apostrophes before the cursor.
    var partialWord: String {
        let word = textBefore.reversed().prefix { $0.isLetter || $0 == "'" || $0 == "’" }.reversed()
        return String(word.drop { !$0.isLetter })
    }

    /// Which language the text before the current word is in.
    func languageContext() -> Multilingual.Context {
        guard let words else { return .init(main: language) }
        // After a swipe the word at the cursor is whole.
        let context = words.context(after: lastSwipe == nil ? String(textBefore.dropLast(partialWord.count)) : textBefore, fallback: language)
        if context.isSure && !isSearching { language = context.main }
        return context
    }

    private func predictions() -> [String] {
        guard fieldContext == .text else { return [] }
        if let lastSwipe { return lastSwipe.others }
        let partial = partialWord.replacingOccurrences(of: "’", with: "'")
        if let first = partial.first {
            return (words?.completions(of: partial, in: languageContext(), learned: learned.words, habits: habits, speller: speller) ?? [])
                .map { first.isUppercase ? $0.prefix(1).uppercased() + $0.dropFirst() : $0 }
        }
        guard isWriting else { return [] }
        let next = words?.next(in: languageContext(), habits: habits) ?? []
        return shift == .off ? next : next.map { $0.prefix(1).uppercased() + $0.dropFirst() }
    }

    /// Replaces the partly typed word instead of appending to it.
    private func accept(_ word: String) {
        let typed = lastSwipe?.word.count ?? partialWord.count
        note(word, after: textBefore.dropLast(typed))
        edit { target in
            for _ in 0..<typed { target.deleteBackward() }
            target.insertText(word + " ")
        }
        hasAutomaticSpace = true
    }

    /// Whether words here are ordinary writing, to correct and learn from.
    var isWriting: Bool {
        guard isTypingText, proxy.autocorrectionType != .no else { return false }
        switch proxy.textContentType {
        case .username, .password, .newPassword, .oneTimeCode: return false
        default: return true
        }
    }

    /// Part of an address, handle, number or hyphenated word.
    private func isFragment(after before: Substring) -> Bool {
        before.last.map { $0.isNumber || "@#/._-\\".contains($0) } ?? false
    }

    func startsSentence(after before: Substring) -> Bool {
        before.isEmpty || before.range(of: #"([.!?]\s+|\n)$"#, options: .regularExpression) != nil
    }

    /// What the word at the cursor will change to when it ends, if anything.
    private func pendingCorrection() -> String? {
        guard isWriting, lastSwipe == nil, emoticon == nil, let words else { return nil }
        let typed = partialWord
        guard let first = typed.first, !keptWords.contains(typed.lowercased()), !learned.contains(typed),
              proxy.documentContextAfterInput?.first?.isLetter != true else { return nil }
        let before = textBefore.dropLast(typed.count)
        if isFragment(after: before) { return nil }
        if typed.count > 1, typed == typed.uppercased() { return nil }
        if let replacement = supplementary[typed.lowercased()] {
            return replacement == typed || !capitalizes && replacement.lowercased() == typed ? nil : replacement
        }

        let isName = first.isUppercase && !startsSentence(after: before)
        let context = languageContext()
        if let cache = correctionCache, cache.typed == typed, cache.context == context { return cache.result }
        // German nouns look like names, so there only another noun will do.
        let mayBeNoun = isName && context.main.code == "de"
        speller.trusts = isName && !mayBeNoun
        var found = words.correction(for: typed, in: context, speller: speller)
        if mayBeNoun, found?.first?.isLowercase == true { found = nil }
        let result = found.map { first.isUppercase ? $0.prefix(1).uppercased() + $0.dropFirst() : capitalizes ? $0 : $0.lowercased() }
        correctionCache = (typed, context, result == typed ? nil : result)
        return correctionCache?.result
    }

    /// Ends the word at the cursor with `ending`, correcting it first.
    func endWord(with ending: String) {
        let typed = partialWord
        let correction = pendingCorrection()
        let dropsSpace = hasAutomaticSpace && ending != "\n" && textBefore.last == " "
        let before = textBefore.dropLast(typed.count)
        let learns = correction == nil && isNewWord(typed, after: before), isFirst = startsSentence(after: before)
        note(correction ?? typed, after: before)
        edit { target in
            if dropsSpace { target.deleteBackward() }
            if let correction {
                for _ in 0..<typed.count { target.deleteBackward() }
                target.insertText(correction)
            }
            target.insertText(ending)
        }
        if let correction { lastCorrection = (typed, correction + ending) } else if learns { learned.add(typed, startsSentence: isFirst) }
    }

    /// Counts a word the user finished, if it is one the keyboard knows.
    func note(_ word: String, after before: Substring, undo: Bool = false) {
        guard isWriting, !word.isEmpty, !isFragment(after: before), let words else { return }
        func known(_ word: String) -> String? {
            let word = word.lowercased().replacingOccurrences(of: "’", with: "'")
            return words.knows(word) || learned.contains(word) ? word : nil
        }
        guard let word = known(word) else { return }
        let previous = words.previous(in: String(before)).flatMap { $0.isEmpty ? "" : known($0) }
        if undo { habits.remove(word, after: previous) } else { habits.add(word, after: previous) }
        // iOS may end the keyboard without telling it.
        pendingSave?.cancel()
        let save = DispatchWorkItem { [weak self] in self?.habits.save() }
        pendingSave = save
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: save)
    }

    /// The next word begins, so the swiped one stays.
    func noteSwipe() {
        guard let word = lastSwipe?.word, textBefore.hasSuffix(word) else { return }
        note(word, after: textBefore.dropLast(word.count))
    }

    /// New words worth remembering: not in the lists, and not an abbreviation.
    private func isNewWord(_ word: String, after before: Substring) -> Bool {
        isWriting && lastSwipe == nil && (3...24).contains(word.count) && word != word.uppercased()
            && !isFragment(after: before) && supplementary[word.lowercased()] == nil && words?.knows(word) == false
    }

    /// The user wants this word as typed, now and later.
    func keep(_ word: String) {
        let before = textBefore.dropLast(word.count)
        if isNewWord(word, after: before) { learned.add(word, startsSentence: startsSentence(after: before), times: LearnedWords.threshold) }
        keptWords.insert(word.lowercased())
        if keptWords.count > 1000 { keptWords.removeFirst() }
        defaults.set(Array(keptWords), forKey: "keptWords")
        correctionCache = nil
    }

    func refreshBar() {
        toolsButton.isHidden = showsEmoji ? !isSearching : (fieldContext != .text || extraTabs.isEmpty)
        // Without the button, suggestions get the whole bar.
        toolsWidthConstraint?.constant = toolsButton.isHidden ? 0 : 40
        toolsLeadingConstraint?.constant = toolsButton.isHidden ? 0 : KeyboardTheme.sidePadding
        let side = KeyboardTheme.sidePadding, lift = KeyboardTheme.barLift
        toolsButton.backgroundColor = .clear
        toolsButton.tintColor = .secondaryLabel
        toolsButton.accessibilityTraits = .button
        if showsEmoji {
            clearBar()
            bar.directionalLayoutMargins = .init(top: 5 - lift, leading: toolsButton.isHidden ? side : 0, bottom: 5 + lift, trailing: side)
            toolsButton.setImage(UIImage(systemName: "xmark"), for: .normal)
            toolsButton.accessibilityLabel = "Close search"
            bar.addArrangedSubview(makeSearchField())
            if isSearching { findEmoji() }
            return
        }
        bar.directionalLayoutMargins = .init(top: 0, leading: 0, bottom: 2 * lift, trailing: 0)
        bar.spacing = 0
        toolsButton.setImage(UIImage(systemName: extraTabs.contains(.symbols) ? "curlybraces" : "plus.forwardslash.minus", withConfiguration: UIImage.SymbolConfiguration(pointSize: 16)), for: .normal)
        toolsButton.accessibilityLabel = "Extra keys"
        if usesExtraKeys {
            toolsButton.backgroundColor = KeyboardTheme.key
            toolsButton.tintColor = .label
            toolsButton.accessibilityTraits.insert(.selected)
            let matches = keywordMatches()
            if !matches.isEmpty {
                showSuggestions(matches) { $0.acceptKeyword($1) }
                return
            }
            clearBar()
            bar.directionalLayoutMargins = .init(top: 6 - lift, leading: 6, bottom: 6 + lift, trailing: side)
            if extraTabs.count > 1 { bar.addArrangedSubview(makeExtraTabs()) }
            return
        }
        if let emoticon {
            showSuggestions(emoticon.emoji) { $0.acceptEmoji($1) }
            return
        }
        let typed = partialWord
        if let correction = pendingCorrection() {
            // Like iOS: what you typed, what it becomes, something else.
            showSuggestions(["“\(typed)”", correction] + predictions().filter { $0 != correction }.prefix(1), highlighted: 1) { keyboard, word in
                guard word == "“\(typed)”" else { keyboard.accept(word); return }
                keyboard.keep(typed)
                keyboard.edit { $0.insertText(" ") }
                keyboard.hasAutomaticSpace = true
            }
            return
        }
        showSuggestions(predictions()) { $0.accept($1) }
    }

    /// Always three slots, so words keep their place as you type.
    private func showSuggestions(_ words: [String], highlighted: Int? = nil, action: @escaping (KeyboardViewController, String) -> Void) {
        if slots[0].superview == nil {
            clearBar()
            slots.forEach(bar.addArrangedSubview)
        }
        for (i, slot) in slots.enumerated() {
            let word = i < words.count ? words[i] : nil
            slot.show(word, divider: i > 0 && highlighted == nil && !words.isEmpty, highlighted: i == highlighted) { [weak self] in
                if let self, let word { action(self, word) }
            }
        }
    }

    private func clearBar() { bar.arrangedSubviews.forEach { $0.removeFromSuperview() } }
}
