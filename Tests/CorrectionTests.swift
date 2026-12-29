import Testing

struct CorrectionTests {
    @Test(arguments: [("teh", "the"), ("thank yuo", "you"), ("i", "I"), ("dont", "don't"), ("becuase", "because")])
    func fixesEnglishSlips(text: String, expected: String) {
        #expect(keyboard("en").corrected(text) == expected)
    }

    @Test(arguments: [("pt", "voce", "você"), ("de", "fur", "für"), ("es", "manana", "mañana"), ("tr", "guzel", "güzel")])
    func givesBackMissingAccents(code: String, typed: String, expected: String) {
        // Even where another dictionary knows the word without them.
        #expect(keyboard(code).corrected(typed, speller: FakeSpeller(words: [typed])) == expected)
    }

    @Test(arguments: ["the", "hello", "ill", "you"])
    func leavesRealWordsAlone(word: String) {
        #expect(keyboard("en").corrected(word) == nil)
    }

    @Test func leavesWordsOfTheOtherLanguagesAlone() {
        #expect(keyboard("en", "pt").corrected("obrigado") == nil)
        #expect(keyboard("pt", "en").corrected("house") == nil)
    }

    @Test func leavesWordsInTheDictionaryAlone() {
        let speller = FakeSpeller(words: ["hellp"])
        #expect(keyboard("en").corrected("hellp") != nil)
        #expect(keyboard("en").corrected("hellp", speller: speller) == nil)
    }

    @Test func theTextTellsTheLanguage() {
        let words = keyboard("en", "pt")
        let english = Language(code: "en"), portuguese = Language(code: "pt")
        #expect(words.context(after: "eu quero uma casa ", fallback: english).main == portuguese)
        #expect(words.context(after: "i would like the ", fallback: portuguese).main == english)
        #expect(words.context(after: "", fallback: portuguese) == .init(main: portuguese, previous: ""))
    }

    @Test(arguments: [("see you", "you"), ("Done. ", ""), ("", ""), ("don’t ", "don't"), ("call 112 ", nil)] as [(String, String?)])
    func findsThePreviousWord(text: String, expected: String?) {
        #expect(keyboard("en").previous(in: text) == expected)
    }
}
