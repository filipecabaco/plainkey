import Testing

struct EmoticonTests {
    @Test(arguments: [(":)", "🙂"), ("hi :-)", "🙂"), ("hello:)", "🙂"), ("Great!:D", "😃"), ("🎉 <3", "❤️"), ("no >:(", "😠"), ("oh :’(", "😢"), ("haha xD", "😆")])
    func findsTheFaceAtTheEnd(text: String, first: String) {
        #expect(Emoticons.match(atEndOf: text)?.emoji.first == first)
    }

    @Test func tellsWhatToReplace() {
        #expect(Emoticons.match(atEndOf: "no >:(")?.typed == ">:(")
        #expect(Emoticons.match(atEndOf: "hi :)")?.typed == ":)")
    }

    @Test(arguments: ["", "hi", ":", "(a)", "https:/", "at 10:3", "(x=)", "foxd", "x<3", ":) "])
    func leavesOtherTextAlone(text: String) { #expect(Emoticons.match(atEndOf: text) == nil) }

    @Test func suggestsEmojiFromTheCatalog() {
        let known = Set(EmojiCatalog(bundle: bundle).categories.flatMap(\.emoji))
        for (face, emoji) in Emoticons.all {
            #expect((1...3).contains(emoji.count) && Set(emoji).count == emoji.count && known.isSuperset(of: emoji), "\(face)")
        }
    }
}
