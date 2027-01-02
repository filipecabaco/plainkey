import UIKit

// The emoji panel and its search.
extension KeyboardViewController {
    private var emojiLimit: Int { shared?[.mostUsedEmoji] ?? Setting.mostUsedEmoji.usual }

    func typeEmoji(_ emoji: String) {
        UIDevice.current.playInputClick()
        // Into the app, also while the keys type a search.
        edit { _ in proxy.insertText(emoji) }
        if emojiLimit > 0 { EmojiUsage.record(emoji, in: defaults) }
    }

    /// The face at the cursor, such as :), if the bar should offer its emoji.
    var emoticon: (typed: String, emoji: [String])? {
        guard suggestsEmoticons, isTypingText, lastSwipe == nil else { return nil }
        return Emoticons.match(atEndOf: textBefore)
    }

    /// Replaces the face at the cursor.
    func acceptEmoji(_ emoji: String) {
        guard let typed = emoticon?.typed else { return }
        // Typing the face took back the space of a suggestion.
        let space = textBefore.dropLast(typed.count).last?.isLetter == true ? " " : ""
        edit { target in
            for _ in 0..<typed.count { target.deleteBackward() }
            target.insertText(space + emoji + " ")
        }
        hasAutomaticSpace = true
        if emojiLimit > 0 { EmojiUsage.record(emoji, in: defaults) }
    }

    func makeEmojiGrid() -> UIView {
        let grid = EmojiGrid(rows: 3, columns: emojiColumns)
        // Counted when the panel opens, so nothing moves while tapping.
        let used = EmojiUsage.top(emojiLimit, in: defaults)
        grid.sections = (used.isEmpty ? [] : [EmojiGrid.Section(title: "Most used", emoji: used)])
            + EmojiCatalog.shared.categories.map { .init(title: $0.name, emoji: $0.emoji) }
        grid.onPick = { [weak self] in self?.typeEmoji($0) }
        grid.onScroll = { [weak self] in self?.highlightCategory($0) }
        emojiGrid = grid
        return grid
    }

    /// ABC and delete, with the categories in place of the space bar.
    func makeEmojiRow() -> UIView {
        let icons = ["face.smiling", "pawprint", "fork.knife", "car", "soccerball", "lightbulb", "number", "flag"]
        let titles = emojiGrid?.sections.compactMap(\.title) ?? []
        let symbols = (titles.count > icons.count ? ["clock"] : []) + icons
        categoryButtons = zip(symbols, titles).enumerated().map { index, category in
            let b = UIButton(type: .custom)
            b.setImage(UIImage(systemName: category.0, withConfiguration: UIImage.SymbolConfiguration(pointSize: 15 * KeyboardTheme.size.scale)), for: .normal)
            b.accessibilityLabel = category.1
            b.addAction(UIAction { [weak self] _ in self?.emojiGrid?.show(section: index) }, for: .touchUpInside)
            return b
        }
        highlightCategory(0)
        let strip = UIStackView(arrangedSubviews: categoryButtons)
        strip.distribution = .fillEqually
        let buttons = withGlobe(["ABC", "⌫"]).map(makeKey)
        keys += buttons
        buttons.forEach { $0.widthAnchor.constraint(equalToConstant: KeyboardTheme.size == .phone ? 46 : 76).isActive = true }
        let row = UIStackView(arrangedSubviews: buttons.dropLast() + [strip] + buttons.suffix(1))
        row.spacing = KeyboardTheme.keySpacing
        return row
    }

    private func highlightCategory(_ index: Int) {
        for (i, b) in categoryButtons.enumerated() {
            b.tintColor = i == index ? .label : .tertiaryLabel
            b.accessibilityTraits = i == index ? [.button, .selected] : .button
        }
    }

    /// One row above the letters, filled by `findEmoji`.
    func makeEmojiResults() -> UIView {
        let grid = EmojiGrid(rows: 1, columns: emojiColumns)
        grid.onPick = { [weak self] in self?.typeEmoji($0) }
        emojiGrid = grid
        findEmoji()
        return grid
    }

    /// English names are known everywhere, so they always count.
    private func loadEmojiNames() -> [EmojiNames] {
        let chosen = words?.sources.map(\.language) ?? []
        return (chosen + [Language(code: "en")].filter { !chosen.contains($0) }).compactMap { EmojiNames(language: $0, bundle: Bundle(for: Self.self)) }
    }

    /// Until something is typed, the most used ones.
    func findEmoji() {
        let names = emojiNames ?? loadEmojiNames()
        emojiNames = names
        let query = searchQuery.text.trimmingCharacters(in: .whitespaces)
        let found = query.isEmpty ? EmojiUsage.top(emojiLimit, in: defaults) : Array(EmojiCatalog.shared.search(query, in: names).prefix(100))
        guard let emojiGrid, emojiGrid.sections.first?.emoji != found else { return }
        emojiGrid.sections = [.init(title: nil, emoji: found)]
    }

    func closeEmoji() {
        showsEmoji = false
        searchQuery.text = ""
        isSearching = false
        // The search has no automatic capitals, so bring them back.
        if shift == .off && wantsCapital { shift = .on }
    }

    /// Looks like a search field, but the keys below do the typing: a
    /// keyboard can't bring up a keyboard for its own text field.
    func makeSearchField() -> UIButton {
        var config = UIButton.Configuration.plain()
        config.image = UIImage(systemName: "magnifyingglass", withConfiguration: UIImage.SymbolConfiguration(pointSize: 14))
        config.imagePadding = 6
        config.contentInsets = .init(top: 0, leading: 10, bottom: 0, trailing: 10)
        config.background.backgroundColor = KeyboardTheme.key
        config.background.cornerRadius = 10
        config.baseForegroundColor = .secondaryLabel
        let isEmpty = searchQuery.text.isEmpty
        let placeholder = "Search emoji"
        var title = AttributedString(isEmpty && !isSearching ? placeholder : searchQuery.text + (isSearching ? "|" : ""))
        title.font = .systemFont(ofSize: 16)
        title.foregroundColor = isEmpty && !isSearching ? .secondaryLabel : .label
        config.attributedTitle = title
        config.titleLineBreakMode = .byTruncatingHead
        let b = UIButton(configuration: config)
        b.contentHorizontalAlignment = .leading
        b.accessibilityLabel = placeholder
        b.accessibilityValue = searchQuery.text
        b.accessibilityTraits = .searchField
        b.addAction(UIAction { [weak self] _ in
            guard let self, !self.isSearching else { return }
            self.isUntouched = false
            self.isSearching = true
            self.symbolPage = nil
            self.shift = .off
            self.rebuild()
        }, for: .touchUpInside)
        return b
    }
}
