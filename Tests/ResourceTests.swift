import Foundation
import Testing

/// What a new language needs. See "Adding a language" in CONTRIBUTING.md.
struct LanguageTests {
    @Test(arguments: Language.listed)
    func hasItsFiles(code: String) {
        let source = keyboard(code).sources[0]
        #expect(source.lexicon.count > 10_000)
        #expect(source.next(after: "") != nil, "No words to start a sentence with")
        #expect(source.next(after: "*") != nil, "No words for after any other")
        #expect(EmojiNames(language: Language(code: code), bundle: bundle) != nil)
        #expect(Language.all.contains(Language(code: code)), "Not in Language.accents")
    }

    @Test func theLayoutFollowsTheFirstLanguage() {
        let settings = emptyDefaults()
        #expect(KeyLayout.chosen(in: settings, for: [Language(code: "fr"), Language(code: "en")]) == .azerty)
        settings.set("qwerty", forKey: KeyLayout.settingKey)
        #expect(KeyLayout.chosen(in: settings, for: [Language(code: "fr")]) == .qwerty)
    }
}

struct SettingTests {
    @Test func startAsAPlainKeyboard() {
        let settings = emptyDefaults()
        #expect(!settings[.numberRow] && !settings[.startsWithEmoji] && !settings[.atKey] && !settings[.emoticons])
        #expect(ExtraTab.chosen { settings[$0] }.isEmpty)
        #expect(settings[.autoCapitalization] && settings[.showsDictation])
        settings.set(true, forKey: Setting.numberRow.key)
        #expect(settings[.numberRow])
    }
}

struct EmojiTests {
    @Test func searchesInTheChosenLanguages() {
        let catalog = EmojiCatalog(bundle: bundle)
        let names = ["en", "pt"].compactMap { EmojiNames(language: Language(code: $0), bundle: bundle) }
        #expect(catalog.search("cat", in: names).prefix(5).contains("🐱"))
        #expect(catalog.search("coracao", in: names).prefix(10).contains("❤️"))
    }

    @Test func theMostUsedComeFirst() {
        let defaults = emptyDefaults()
        for emoji in ["🎉", "🐱", "🐱"] { EmojiUsage.record(emoji, in: defaults) }
        #expect(EmojiUsage.top(10, in: defaults) == ["🐱", "🎉"])
        #expect(EmojiUsage.top(0, in: defaults).isEmpty)
    }
}

struct ExtraKeyTests {
    static let all = ExtraTab.chosen { _ in true }

    @Test(arguments: all)
    func fitsThePages(tab: ExtraTab) {
        #expect(!tab.pages.isEmpty)
        for page in tab.pages {
            #expect(page.count <= 4)
            #expect(page.last?.first == "ABC" && page.joined().contains("⌫") && page.joined().contains("↵"))
        }
        let keys = tab.pages.flatMap { $0.dropLast().joined() }.filter { !$0.isEmpty && !("0"..."9").contains($0) }
        #expect(Set(keys).count == keys.count, "The same key twice")
    }

    @Test func theNumberPadTypesWhatSpreadsheetsAccept() {
        let keys = ExtraTab.numbers.pages[0].joined()
        #expect(ExtraTab.numbers.pages[0].allSatisfy { $0.count == 6 })
        for key in "0123456789+-*/=%().," { #expect(keys.contains(String(key))) }
    }

    @Test func everyMathPageHasTheDigits() {
        for page in ExtraTab.math.pages { #expect(page.dropLast().allSatisfy { $0.count == 10 } && page[0].joined() == "1234567890") }
    }

    @Test func eachSetIsChosenOnItsOwn() {
        let settings = emptyDefaults()
        settings.set(true, forKey: CodeLanguage.markdown.setting.key)
        #expect(ExtraTab.chosen { settings[$0] }.isEmpty)
        settings.set(true, forKey: Setting.mathKeys.key)
        #expect(ExtraTab.chosen { settings[$0] } == [.math])
        // As the app saved it before there were other sets.
        settings.set(true, forKey: "programmerKeyboard")
        #expect(ExtraTab.chosen { settings[$0] } == [.math, .symbols, .language(.markdown)])
    }

    @Test func markdownIsForWriting() {
        #expect(!ExtraTab.language(.markdown).isCode && ExtraTab.language(.rust).isCode)
        #expect(CodeLanguage.markdown.keywords.contains("- [ ] "))
    }
}

struct CodeTests {

    @Test(arguments: ["let x = 1", "def total(a, b)", "if (a === b)", "#!/bin/bash"])
    func recognisesCode(text: String) { #expect(CodeText.looksLikeCode(text)) }

    @Test(arguments: ["let me know", "class starts at nine", "see you; bye", ""])
    func recognisesProse(text: String) { #expect(!CodeText.looksLikeCode(text)) }

    @Test func findsKeywordsFromAFewLetters() {
        #expect(Fuzzy.search("cnsl", in: CodeLanguage.javascript.keywords).first == "console.log")
        #expect(Fuzzy.search("rtn", in: CodeLanguage.rust.keywords).first == "return")
    }
}
