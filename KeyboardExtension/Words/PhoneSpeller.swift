import UIKit

/// iOS's own spelling dictionaries.
final class PhoneSpeller: Speller {
    private let checker = UITextChecker()
    private var dictionaries: [Language: [String]] = [:]
    private var works: [Language: Bool] = [:]
    /// Accepts every word, as for names.
    var trusts = false

    private func dictionaries(for language: Language) -> [String] {
        if let known = dictionaries[language] { return known }
        dictionaries[language] = language.dictionaries
        return language.dictionaries
    }

    private func range(_ word: String) -> NSRange { NSRange(location: 0, length: word.utf16.count) }

    func canCheck(_ language: Language, knowing word: String) -> Bool {
        if trusts { return true }
        if let known = works[language] { return known }
        let result = isMisspelled("qxzjwv", in: language) && !isMisspelled(word, in: language)
        works[language] = result
        return result
    }

    func isMisspelled(_ word: String, in language: Language) -> Bool {
        let dictionaries = dictionaries(for: language)
        return !trusts && !dictionaries.isEmpty && !dictionaries.contains {
            checker.rangeOfMisspelledWord(in: word, range: range(word), startingAt: 0, wrap: false, language: $0).location == NSNotFound
        }
    }

    func guesses(for word: String, in language: Language) -> [String] {
        dictionaries(for: language).first.flatMap { checker.guesses(forWordRange: range(word), in: word, language: $0) } ?? []
    }

    func completions(of word: String, in language: Language) -> [String] {
        dictionaries(for: language).first.flatMap { checker.completions(forPartialWordRange: range(word), in: word, language: $0) } ?? []
    }
}
