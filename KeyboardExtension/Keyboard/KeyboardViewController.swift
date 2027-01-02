import UIKit

/// Plainkey — custom keyboard extension.
///
/// Context: the field type comes only from `textDocumentProxy` traits
/// (`keyboardType`, `textContentType`), never from the typed text, so the
/// layout can't change under the user's fingers mid-word. Secure and
/// phone-pad fields always get the system keyboard, so they have no layout.
///
/// Structure: one bar on top (suggestions) and the key area below it. The
/// emoji panel replaces the key area. The {} button left of the bar
/// turns the extra keys on and off, if the app has any of them on.
///
/// LIMITATIONS (see README.md):
/// - It doesn't ask for "Full Access", so iOS gives it no network or pasteboard.
/// - Suggestions, autocorrect and swipe typing look no further back than the
///   word before.
final class KeyboardViewController: UIInputViewController {

    enum Shift { case off, on, locked }

    /// The language last written, for when the text doesn't tell.
    var language = Language(code: "en") {
        didSet { if language != oldValue { defaults.set(language.code, forKey: "language") } }
    }
    /// Chosen in the app, up to three.
    var languages: [Language] = []
    var layout: KeyLayout = .qwerty
    let defaults = UserDefaults.standard
    /// Turned on in the app, none at first.
    var extraTabs: [ExtraTab] = []
    /// The extra keys, or the letters that go with code. On by itself only when
    /// a field opens with code in it.
    var usesExtraKeys = false
    var extraPlace = (tab: 0, page: 0)
    /// The app's settings, which the keyboard can only read.
    let shared = UserDefaults.shared
    var showsEmoji = false
    /// nil = letters, 0 = "123" page, 1 = "#+=" page.
    var symbolPage: Int?
    /// Letters without leaving the code keys, reached with ABC and left with {}.
    var showsCodeLetters = false
    var shift: Shift = .off
    var lastShiftTap = Date.distantPast
    /// When a non-space character was last typed; see `wantsCapital`.
    var lastCharacterTyped = Date.distantPast
    var renderedContext: FieldContext?
    var deleteTimer: Timer?

    var words: Multilingual?
    lazy var learned = LearnedWords(defaults: defaults)
    lazy var habits = Habits(defaults: defaults)
    var showsNumberRow = false
    /// A comma and a period beside the space bar.
    var showsPunctuation = false
    /// An @ beside the space bar, also outside email fields.
    var showsAt = false
    /// Emoji in the bar for :) and other faces.
    var suggestsEmoticons = false
    /// After a crash while opening: no emoji first, extra keys or extra row.
    private var startsPlain = false
    private var openingTimer: Timer?
    private static var isOpening = false
    /// No key pressed since the keyboard opened.
    var isUntouched = false
    /// Sliding over the letters moves the cursor instead of typing words.
    var swipeMovesCursor = false
    /// Off: sentences, "i" and names stay the way they were typed.
    var capitalizes = true
    /// Where the finger was when the cursor last moved.
    var swipeCursorX: CGFloat?
    var swipeHasMoved = false
    /// The word a swipe just typed and the other words it could have been.
    var lastSwipe: (word: String, others: [String])?

    /// The last automatic correction, which the next delete takes back.
    var lastCorrection: (typed: String, inserted: String)?
    /// The space after a tapped suggestion, which punctuation replaces.
    var hasAutomaticSpace = false
    var lastSpaceTap = Date.distantPast
    let speller = PhoneSpeller()
    /// Contact names and text replacements from iOS, by lowercased input.
    var supplementary: [String: String] = [:]
    /// Words the user kept after a correction. Stored on the device only.
    lazy var keptWords = Set(defaults.stringArray(forKey: "keptWords") ?? [])
    var correctionCache: (typed: String, context: Multilingual.Context, result: String?)?

    enum Hold { case accents(AccentPicker), cursor(lastX: CGFloat) }
    weak var pressedKey: KeyButton?
    var hold: Hold?
    var holdTimer: Timer?
    /// A finger that went down on 123 and may slide to a symbol.
    var symbolSlide: (key: KeyButton, start: CGPoint, target: KeyButton?)?

    let searchQuery = SearchQuery()
    weak var emojiGrid: EmojiGrid?
    var categoryButtons: [UIButton] = []
    /// The keys are typing an emoji search instead of into the app.
    var isSearching = false { didSet { if !isSearching { emojiNames = nil } } }
    /// Only kept while searching.
    var emojiNames: [EmojiNames]?

    var proxy: UITextDocumentProxy { textDocumentProxy }
    /// Where the keys type, and the text already there.
    var target: UIKeyInput { isSearching ? searchQuery : proxy }
    var textBefore: String { isSearching ? searchQuery.text : proxy.documentContextBeforeInput ?? "" }

    let swipeTrail = SwipeTrail()
    let callout = KeyCallout()
    lazy var swipe = SwipeRecognizer(target: self, action: #selector(handleSwipe))
    let toolsButton = UIButton(type: .system)
    let bar = UIStackView()
    let slots = (0..<3).map { _ in SuggestionButton() }
    let keyArea = KeyArea()
    var pendingSync: DispatchWorkItem?
    var pendingSave: DispatchWorkItem?
    var keys: [KeyButton] = []
    private var heightConstraint: NSLayoutConstraint?
    var toolsWidthConstraint: NSLayoutConstraint?
    var toolsLeadingConstraint: NSLayoutConstraint?
    private var keySideConstraints: [NSLayoutConstraint] = []

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = KeyboardTheme.background
        KeyboardTheme.size = size(forWidth: UIScreen.main.bounds.width)
        buildUI()
        requestSupplementaryLexicon { [weak self] lexicon in
            let entries = lexicon.entries.map { ($0.userInput.lowercased(), $0.documentText) }
            DispatchQueue.main.async { self?.supplementary = Dictionary(entries, uniquingKeysWith: { first, _ in first }) }
        }
        registerForTraitChanges([UITraitVerticalSizeClass.self]) { (self: Self, _: UITraitCollection) in
            if self.renderedContext != nil { self.rebuild() }
        }
    }

    /// iPad turned, or its keyboard made small.
    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        let size = size(forWidth: view.bounds.width)
        guard view.bounds.width > 0, size != KeyboardTheme.size else { return }
        KeyboardTheme.size = size
        if renderedContext != nil { rebuild() }
    }

    func size(forWidth width: CGFloat) -> KeyboardTheme.Size {
        guard traitCollection.userInterfaceIdiom == .pad, width > 600 else { return .phone }
        let screen = UIScreen.main.bounds
        return width > min(screen.width, screen.height) + 1 ? .padLandscape : .pad
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        noteOpening()
        readLanguages()
        isUntouched = true
        openWhenReady()
    }

    /// The field usually can be read from here on, but not always at once.
    private func openWhenReady(attempts: Int = 40) {
        if ProxyIsReady(textDocumentProxy) {
            fieldChanged()
        } else if attempts > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in self?.openWhenReady(attempts: attempts - 1) }
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // iOS holds back touches near the screen's edges in case they are its
        // own gestures, which makes the outer keys lag.
        view.window?.gestureRecognizers?.forEach { $0.delaysTouchesBegan = false }
        settleOpening()
        // Not every change to the field is announced.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.settleOpening() }
    }

    /// If the last opening never got this far, it crashed. Opening the same way
    /// again would lock the user out, so this time only the letters show.
    private func noteOpening() {
        // iOS can open it twice in a row, which is no crash.
        startsPlain = !Self.isOpening && defaults.bool(forKey: "isOpening")
        Self.isOpening = true
        defaults.set(true, forKey: "isOpening")
        openingTimer?.invalidate()
        openingTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { [weak self] _ in self?.noteOpened() }
    }

    private func noteOpened() {
        openingTimer?.invalidate()
        openingTimer = nil
        Self.isOpening = false
        defaults.removeObject(forKey: "isOpening")
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        noteOpened()
        stopDeleting()
        cancelHold()
        endSymbolSlide()
        callout.removeFromSuperview()
        closeEmoji()
        habits.save()
    }

    /// Fires after edits, and when focus moves to another field without the
    /// keyboard being dismissed.
    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        guard renderedContext != nil else { return }
        if fieldContext != renderedContext {
            fieldChanged()
        } else {
            updateReturnKey()
            scheduleSync()
        }
    }

    /// Loads the words of the languages chosen in the app, if they changed.
    private func readLanguages() {
        var chosen = Language.chosen(in: shared)
        let layout = KeyLayout.chosen(in: shared, for: chosen)
        // In case it was their memory that crashed it.
        if startsPlain { chosen = [chosen[0]] }
        guard chosen != languages || layout != self.layout else { return }
        languages = chosen
        self.layout = layout
        let last = Language(code: defaults.string(forKey: "language") ?? "")
        language = chosen.contains(last) ? last : chosen[0]
        // The old words go first: both at once could be too much memory.
        words = nil
        correctionCache = nil
        let bundle = Bundle(for: Self.self)
        // Off the main thread, so the keyboard appears without waiting for it.
        Task { [weak self] in
            let loaded = await Task.detached(priority: .userInitiated) { [chosen] in
                Multilingual(languages: chosen, layout: layout, bundle: bundle)
            }.value
            guard let self, self.languages == chosen, self.layout == layout else { return }
            self.words = loaded
            self.correctionCache = nil
            if self.renderedContext != nil { self.refreshBar() }
        }
    }

    /// The app can only ask for this: it can't reach the keyboard's storage.
    private func forgetWordsIfAsked() {
        let asked = shared?[.forgetWordsAt] ?? 0
        guard asked > defaults.double(forKey: "forgotWordsAt") else { return }
        defaults.set(asked, forKey: "forgotWordsAt")
        learned.removeAll()
        habits.removeAll()
        keptWords = []
        defaults.removeObject(forKey: "keptWords")
        correctionCache = nil
    }

    private func fieldChanged() {
        closeEmoji()
        lastSwipe = nil
        lastCorrection = nil
        hasAutomaticSpace = false
        showsEmoji = false
        symbolPage = nil
        showsCodeLetters = false
        showsNumberRow = setting(.numberRow)
        showsPunctuation = setting(.punctuationKeys)
        showsAt = setting(.atKey)
        suggestsEmoticons = setting(.emoticons)
        swipeMovesCursor = setting(.swipeMovesCursor)
        // iOS draws the microphone, and hides it for keyboards that claim their own.
        hasDictationKey = !setting(.showsDictation)
        readLanguages()
        capitalizes = setting(.autoCapitalization)
        forgetWordsIfAsked()
        extraTabs = ExtraTab.chosen(setting)
        let symbols = extraTabs.firstIndex(of: .symbols)
        usesExtraKeys = symbols != nil && fieldContext == .text && CodeText.looksLikeCode(proxy.documentContextBeforeInput ?? "")
        extraPlace = (symbols ?? 0, 0)
        shift = wantsCapital ? .on : .off
        if startsWithEmoji { showsEmoji = true }
        rebuild()
    }

    /// As it is by default after a crash while opening.
    private func setting<Value>(_ setting: Setting<Value>) -> Value { startsPlain ? setting.usual : shared?[setting] ?? setting.usual }

    private var startsWithEmoji: Bool { setting(.startsWithEmoji) && expectsReply }

    /// While opening, iOS may still describe the previous field, so the choice
    /// between emoji and letters stands only once a key is pressed.
    func settleOpening() {
        guard isUntouched, renderedContext != nil, !isSearching, symbolPage == nil, startsWithEmoji != showsEmoji else { return }
        fieldChanged()
    }

    /// An empty message, not a search, an address bar or a login.
    private var expectsReply: Bool {
        // Fields without a content type report an empty one.
        let contentType = proxy.textContentType?.rawValue ?? ""
        // Some apps keep an invisible character in an empty field.
        let text = (proxy.documentContextBeforeInput ?? "") + (proxy.documentContextAfterInput ?? "")
        let isEmpty = text.isEmpty ? !proxy.hasText : text.unicodeScalars.allSatisfy { $0.properties.isWhitespace || [.format, .control].contains($0.properties.generalCategory) }
        guard fieldContext == .text, contentType.isEmpty, isEmpty else { return false }
        switch proxy.returnKeyType {
        case .search, .google, .yahoo, .go, .route, .join: return false
        default: return true
        }
    }

    // MARK: - Context detection (traits only)

    enum FieldContext {
        case text, email, url, number, decimal
    }

    var fieldContext: FieldContext {
        switch proxy.keyboardType {
        case .emailAddress: return .email
        case .URL: return .url
        case .numberPad, .asciiCapableNumberPad: return .number
        case .decimalPad: return .decimal
        default: break
        }
        switch proxy.textContentType {
        case .emailAddress: return .email
        case .URL: return .url
        default: return .text
        }
    }

    var isNumberPad: Bool { fieldContext == .number || fieldContext == .decimal }
    /// The keys type ordinary text into the app, rather than code or a search.
    var isTypingText: Bool { fieldContext == .text && !isSearching && !usesExtraKeys }

    /// The keys go blank while a finger moves the cursor, as on iOS.
    var isTrackpad = false {
        didSet {
            guard isTrackpad != oldValue else { return }
            UIView.animate(withDuration: 0.15, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState]) { [self] in
                keys.forEach { $0.isBlank = isTrackpad }
                bar.alpha = isTrackpad ? 0 : 1
                toolsButton.alpha = bar.alpha
            }
        }
    }

    // MARK: - UI

    private func buildUI() {
        toolsButton.layer.cornerRadius = KeyboardTheme.keyCornerRadius
        toolsButton.layer.cornerCurve = .continuous
        toolsButton.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.isUntouched = false
            if self.showsEmoji {
                self.isSearching = false
                self.searchQuery.text = ""
                self.symbolPage = nil
            } else {
                self.usesExtraKeys.toggle()
                self.showExtraKeys(tab: self.lastExtraTab)
            }
            self.rebuild()
        }, for: .touchUpInside)

        swipe.letterFrame = { [weak self] point in
            guard let self, self.canSwipe, let key = self.letterKey(at: point) else { return nil }
            return key.convert(key.bounds, to: self.view)
        }
        view.addGestureRecognizer(swipe)

        bar.axis = .horizontal
        bar.distribution = .fillEqually
        bar.isLayoutMarginsRelativeArrangement = true
        keyArea.axis = .vertical
        keyArea.distribution = .fillEqually
        keyArea.choose = { [weak self] key, point in self?.chooseKey(key, at: point) ?? key }

        for v in [toolsButton, bar, keyArea] {
            v.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(v)
        }
        let side = KeyboardTheme.sidePadding
        let toolsWidth = toolsButton.widthAnchor.constraint(equalToConstant: 40)
        toolsWidthConstraint = toolsWidth
        let toolsLeading = toolsButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: side)
        toolsLeadingConstraint = toolsLeading
        let height = view.heightAnchor.constraint(equalToConstant: 260)
        height.priority = UILayoutPriority(999)
        heightConstraint = height
        keySideConstraints = [
            keyArea.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: side),
            view.trailingAnchor.constraint(equalTo: keyArea.trailingAnchor, constant: side),
        ]
        NSLayoutConstraint.activate(keySideConstraints + [
            toolsButton.centerYAnchor.constraint(equalTo: view.topAnchor, constant: KeyboardTheme.barHeight / 2 - KeyboardTheme.barLift),
            toolsLeading,
            toolsWidth,
            toolsButton.heightAnchor.constraint(equalToConstant: 34),

            bar.topAnchor.constraint(equalTo: view.topAnchor),
            bar.leadingAnchor.constraint(equalTo: toolsButton.trailingAnchor),
            bar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bar.heightAnchor.constraint(equalToConstant: KeyboardTheme.barHeight),

            keyArea.topAnchor.constraint(equalTo: bar.bottomAnchor, constant: 2),
            keyArea.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -4),
            height,
        ])
    }

    var isCompactHeight: Bool { traitCollection.verticalSizeClass == .compact }

    var emojiColumns: CGFloat { isCompactHeight ? 14.5 : KeyboardTheme.size.emojiColumns }

    /// At least four rows, so shorter layouts get taller keys instead of
    /// making the keyboard jump.
    private func updateMetrics(rowCount: Int) {
        // Pages without the number row keep its height.
        let rows = CGFloat(max(rowCount, showsNumberRow && !isCompactHeight && !isNumberPad ? 5 : 4))
        let (rowHeight, gap): (CGFloat, CGFloat) = isCompactHeight ? (32, 6) : KeyboardTheme.size.row(count: rows)
        keySideConstraints.forEach { $0.constant = KeyboardTheme.sidePadding }
        keyArea.spacing = gap
        heightConstraint?.constant = KeyboardTheme.barHeight + 2 + rows * rowHeight + (rows - 1) * gap + 4
    }

    func rebuild() {
        renderedContext = fieldContext
        cancelHold()
        callout.removeFromSuperview()
        refreshBar()

        for row in keyArea.arrangedSubviews {
            if let slide = symbolSlide, slide.key.isDescendant(of: row) {
                // Removing it would end the touch that is sliding from its 123.
                keyArea.removeArrangedSubview(row)
                row.alpha = 0
            } else {
                row.removeFromSuperview()
            }
        }
        keys = []
        let rows = currentRows()
        updateMetrics(rowCount: rows.count + (isSearching ? 1 : 0))
        if showsEmoji && !isSearching {
            keyArea.distribution = .fill
            keyArea.addArrangedSubview(makeEmojiGrid())
            let row = makeEmojiRow()
            row.heightAnchor.constraint(equalToConstant: isCompactHeight ? 32 : KeyboardTheme.size.row(count: 4).height).isActive = true
            keyArea.addArrangedSubview(row)
        } else {
            keyArea.distribution = .fillEqually
            if isSearching { keyArea.addArrangedSubview(makeEmojiResults()) }
            rows.forEach { keyArea.addArrangedSubview(makeRow($0)) }
        }
        if isTrackpad { keys.forEach { $0.isBlank = true } }
        updateShiftedKeys()
        updateReturnKey()
    }
}

/// Lets the keyboard's root view play the system key click.
extension UIInputView: @retroactive UIInputViewAudioFeedback {
    public var enableInputClicksWhenVisible: Bool { true }
}
