import CoreGraphics
import Foundation

/// The tests' own bundle has the word lists: it is built with the keyboard's
/// sources instead of running inside it, as extensions can't host tests.
let bundle = Bundle(for: BundleMarker.self)
private final class BundleMarker {}

/// Stands in for iOS's dictionaries, which differ between machines.
struct FakeSpeller: Speller {
    var words: Set<String> = []

    func canCheck(_ language: Language, knowing word: String) -> Bool { true }
    func isMisspelled(_ word: String, in language: Language) -> Bool { !words.contains(word.lowercased()) }
    func guesses(for word: String, in language: Language) -> [String] { [] }
    func completions(of word: String, in language: Language) -> [String] { [] }
}

/// The languages with their real word lists.
func keyboard(_ codes: String...) -> Multilingual {
    Multilingual(languages: codes.map(Language.init), layout: .qwerty, bundle: bundle)
}

extension Multilingual {
    /// What the last word of `text` becomes, or nil if it is left alone.
    func corrected(_ text: String, speller: FakeSpeller = FakeSpeller()) -> String? {
        let word = String(text.split(separator: " ").last ?? "")
        let context = context(after: String(text.dropLast(word.count)), fallback: sources[0].language)
        return correction(for: word, in: context, speller: speller)
    }

    func completed(_ text: String, habits: Habits? = nil) -> [String] {
        let word = String(text.split(separator: " ").last ?? "")
        let context = context(after: String(text.dropLast(word.count)), fallback: sources[0].language)
        return completions(of: word, in: context, learned: [], habits: habits, speller: FakeSpeller())
    }
}

/// Storage of its own for each test, empty at first.
func emptyDefaults() -> UserDefaults {
    let name = "test-" + UUID().uuidString
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return defaults
}

/// Letter keys of 36 × 42 points, with the usual gaps.
func keyFrames(_ layout: KeyLayout = .qwerty) -> [Character: CGRect] {
    var frames: [Character: CGRect] = [:]
    for (y, row) in layout.rows.enumerated() {
        let inset = y == 2 ? 1.5 : Double(10 - row.count) / 2
        for (x, letter) in row.enumerated() {
            frames[letter] = CGRect(x: (Double(x) + inset) * 39, y: Double(y) * 54, width: 36, height: 42)
        }
    }
    return frames
}
