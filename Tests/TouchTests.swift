import CoreGraphics
import Testing

struct TouchTests {
    private let frames = keyFrames()

    @Test(arguments: ["hello", "world", "thanks", "keyboard"])
    func swipingOverTheLettersFindsTheWord(word: String) {
        let centers = frames.mapValues { CGPoint(x: $0.midX, y: $0.midY) }
        let decoder = SwipeDecoder(sources: [(keyboard("en").sources[0].lexicon, 0)], keyCenters: centers, keyWidth: 36)
        #expect(decoder.words(for: word.map { centers[$0]! }).first == word)
    }

    @Test func theMiddleOfAKeyAlwaysTypesIt() {
        let keys = frames.map { (letter: $0.key.asciiValue!, frame: $0.value) }
        for key in keys {
            let middle = CGPoint(x: key.frame.midX, y: key.frame.midY)
            // Even where every other letter is far likelier.
            let chances = (97...122).map { $0 == Int(key.letter) ? 1e-9 : 0.04 }
            #expect(TouchModel.letter(at: middle, nearest: key.letter, keys: keys, chances: chances) == key.letter)
        }
    }

    @Test func betweenTwoKeysTheWordDecides() {
        let words = keyboard("en"), keys = frames.map { (letter: $0.key.asciiValue!, frame: $0.value) }
        let context = words.context(after: "", fallback: Language(code: "en"))
        // Just on the r side of the gap between e and r, after "th".
        let point = CGPoint(x: frames["r"]!.minX, y: frames["r"]!.midY)
        let letter = TouchModel.letter(at: point, nearest: UInt8(ascii: "r"), keys: keys, chances: words.nextLetters(after: "th", in: context))
        #expect(letter == UInt8(ascii: "e"))
    }
}
