import Testing

struct SuggestionTests {
    @Test func completesWords() {
        #expect(keyboard("en").completed("tomor").first == "tomorrow")
        #expect(keyboard("pt").completed("obrig").contains("obrigado"))
    }

    @Test func habitsMoveWordsUp() {
        let words = keyboard("en")
        #expect(!words.completed("th").contains("Thursday"))
        var habits = Habits(defaults: emptyDefaults())
        for _ in 0..<40 { habits.add("thursday", after: nil) }
        #expect(words.completed("th", habits: habits).contains("Thursday"))
    }

    @Test func habitsSuggestTheNextWord() {
        let words = keyboard("en"), context = words.context(after: "see you ", fallback: Language(code: "en"))
        var habits = Habits(defaults: emptyDefaults())
        for _ in 1..<Habits.threshold { habits.add("thursday", after: "you") }
        #expect(words.next(in: context, habits: habits).first != "Thursday")
        habits.add("thursday", after: "you")
        #expect(words.next(in: context, habits: habits).first == "Thursday")
    }
}

struct HabitsTests {
    @Test func areKeptUntilForgotten() {
        let defaults = emptyDefaults()
        var habits = Habits(defaults: defaults)
        for _ in 0..<Habits.threshold { habits.add("thursday", after: "you") }
        habits.save()
        #expect(Habits(defaults: defaults).next(after: "you") == ["thursday"])
        habits.removeAll()
        #expect(Habits(defaults: defaults).next(after: "you").isEmpty)
        #expect(Habits(defaults: defaults).words(startingWith: "").isEmpty)
    }

    @Test func undoingACorrectionTakesItBack() {
        var habits = Habits(defaults: emptyDefaults())
        for _ in 0..<Habits.threshold { habits.add("the", after: "") }
        habits.remove("the", after: "")
        #expect(habits.next(after: "").isEmpty)
        for _ in 1..<Habits.threshold { habits.remove("the", after: "") }
        #expect(habits.words(startingWith: "t").isEmpty)
    }

    @Test func rareWordsFadeAndFrequentOnesStay() {
        var habits = Habits(defaults: emptyDefaults())
        for _ in 0..<20 { habits.add("often", after: nil) }
        for i in 0..<1500 { habits.add("rare\(i)", after: nil) }
        #expect(habits.words(startingWith: "often") == ["often"])
        #expect(habits.words(startingWith: "").count <= 1000)
    }
}

struct LearnedWordsTests {
    @Test func learnsAWordTypedThreeTimes() {
        let defaults = emptyDefaults()
        var learned = LearnedWords(defaults: defaults)
        learned.add("Plainkey", startsSentence: false)
        learned.add("Plainkey", startsSentence: false)
        #expect(!learned.contains("plainkey"))
        learned.add("Plainkey", startsSentence: false)
        #expect(LearnedWords(defaults: defaults).words.map(\.word) == ["Plainkey"])
    }

    @Test func ignoresTheCapitalOfASentence() {
        var learned = LearnedWords(defaults: emptyDefaults())
        learned.add("Whatevs", startsSentence: true, times: LearnedWords.threshold)
        #expect(learned.words.map(\.word) == ["whatevs"])
    }
}
