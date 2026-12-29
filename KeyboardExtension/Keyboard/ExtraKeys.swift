import UIKit

// The extra keys: numbers, math, code, and the tabs between them.
extension KeyboardViewController {
    var extraTab: ExtraTab? { extraTabs.indices.contains(extraPlace.tab) ? extraTabs[extraPlace.tab] : nil }

    /// Shown instead of the letters.
    var showsExtraKeys: Bool { usesExtraKeys && !isSearching && !showsCodeLetters && symbolPage == nil }

    func showExtraKeys(tab: Int, page: Int = 0) {
        extraPlace = (tab, page)
        showsCodeLetters = false
        symbolPage = nil
        defaults.set(extraTab?.id, forKey: "extraTab")
    }

    /// The tab that was open last, if it is still turned on.
    var lastExtraTab: Int {
        let id = defaults.string(forKey: "extraTab")
        return extraTabs.firstIndex { $0.id == id } ?? 0
    }

    /// ‹ and › go on into the next tab.
    func turnPage(by step: Int) {
        let (tab, page) = extraPlace
        if extraTabs[tab].pages.indices.contains(page + step) {
            showExtraKeys(tab: tab, page: page + step)
        } else if extraTabs.indices.contains(tab + step) {
            showExtraKeys(tab: tab + step, page: step > 0 ? 0 : extraTabs[tab + step].pages.count - 1)
        }
    }

    /// What is being typed in code: "console.l", or "size_".
    private var partialCode: String {
        let word = String(textBefore.reversed().prefix { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "." }.reversed())
        return word.contains(where: \.isLetter) ? word : ""
    }

    /// Keywords of the language whose tab was open, or of all the chosen ones
    /// after Symbols. Empty unless letters are being typed.
    func keywordMatches() -> [String] {
        guard showsCodeLetters, symbolPage == nil, let extraTab, !partialCode.isEmpty else { return [] }
        let tabs = extraTab == .symbols ? extraTabs.filter(\.isCode) : [extraTab]
        let languages = tabs.compactMap { if case .language(let language) = $0 { language } else { nil } }
        var seen = Set<String>()
        let words = languages.flatMap(\.keywords).filter { seen.insert($0).inserted }
        let typed = partialCode
        let matches = Fuzzy.search(typed, in: words)
        // "user.fil" is after a method, not a keyword called user.
        return (matches.isEmpty ? Fuzzy.search(codeQuery, in: words) : matches).filter { $0 != typed }
    }

    /// The part after the last dot.
    private var codeQuery: String { partialCode.split(separator: ".", omittingEmptySubsequences: false).last.map(String.init) ?? "" }

    func acceptKeyword(_ word: String) {
        let typed = Fuzzy.penalty(partialCode, word) == nil ? codeQuery : partialCode
        let before = textBefore.dropLast(typed.count)
        // Don't repeat symbols already typed, such as the "</" of "</div>".
        let symbols = word.prefix { !$0.isLetter }
        let repeated = (0...symbols.count).last { before.hasSuffix(symbols.prefix($0)) } ?? 0
        edit { target in
            for _ in 0..<(typed.count + repeated) { target.deleteBackward() }
            target.insertText(word)
        }
    }

    /// None is selected while the letters show.
    func makeExtraTabs() -> UIView {
        let selected = showsExtraKeys ? extraPlace.tab : nil
        let tabs = extraTabs.map(\.title).enumerated().map { index, title in
            let b = UIButton(type: .custom)
            b.setTitle(title, for: .normal)
            b.setTitleColor(.label, for: .normal)
            b.setTitleColor(.secondaryLabel, for: .highlighted)
            let font = UIFont.systemFont(ofSize: 15, weight: index == selected ? .semibold : .regular)
            b.titleLabel?.font = font
            b.widthAnchor.constraint(equalToConstant: ceil(title.size(withAttributes: [.font: font]).width) + 24).isActive = true
            b.layer.cornerRadius = KeyboardTheme.keyCornerRadius
            b.layer.cornerCurve = .continuous
            if index == selected {
                b.backgroundColor = KeyboardTheme.key
                b.accessibilityTraits.insert(.selected)
            }
            b.addAction(UIAction { [weak self] _ in
                guard let self else { return }
                self.showExtraKeys(tab: index)
                self.rebuild()
            }, for: .touchUpInside)
            return b
        }
        return TabScroller(tabs, showing: extraPlace.tab)
    }
}

/// A row of tabs that scrolls sideways when they don't fit.
private final class TabScroller: UIScrollView {
    private let tabs: UIStackView
    private var shown: Int?

    init(_ buttons: [UIButton], showing index: Int) {
        tabs = UIStackView(arrangedSubviews: buttons)
        shown = index
        super.init(frame: .zero)
        hideEdgeEffects()
        showsHorizontalScrollIndicator = false
        tabs.translatesAutoresizingMaskIntoConstraints = false
        addSubview(tabs)
        NSLayoutConstraint.activate([
            tabs.leadingAnchor.constraint(equalTo: contentLayoutGuide.leadingAnchor),
            tabs.trailingAnchor.constraint(equalTo: contentLayoutGuide.trailingAnchor),
            tabs.topAnchor.constraint(equalTo: contentLayoutGuide.topAnchor),
            tabs.bottomAnchor.constraint(equalTo: contentLayoutGuide.bottomAnchor),
            tabs.heightAnchor.constraint(equalTo: frameLayoutGuide.heightAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    // Buttons normally keep a drag that starts on them.
    override func touchesShouldCancel(in view: UIView) -> Bool { true }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let shown, bounds.width > 0, contentSize.width > 0 else { return }
        self.shown = nil
        tabs.layoutIfNeeded()
        // Centred, so the neighbours can be seen and tapped.
        let middle = tabs.arrangedSubviews[shown].frame.midX - bounds.width / 2
        contentOffset.x = min(max(middle, 0), max(contentSize.width - bounds.width, 0))
    }
}
