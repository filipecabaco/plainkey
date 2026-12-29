import Foundation

/// How often the user types each word, and which word they type after it, to
/// suggest those first. Counts only, never sentences, on this device only.
struct Habits {
    private struct Usage: Codable {
        var words: [String: Int] = [:]
        /// By the word before, "" at the start of a sentence.
        var pairs: [String: [String: Int]] = [:]
    }

    private static let key = "habits"
    /// Fewer could be chance.
    static let threshold = 3
    /// The word lists weigh as much as this many typed words, and as this many
    /// after the same word.
    private static let listWeight: Float = 3000, pairWeight: Float = 50

    private let defaults: UserDefaults
    private var usage: Usage
    private var total: Int
    private var isSaved = true
    /// Each word as `Lexicon.fold` has it, to find those that start with some letters.
    private var folded: [String: String]

    init(defaults: UserDefaults) {
        self.defaults = defaults
        usage = defaults.data(forKey: Self.key).flatMap { try? PropertyListDecoder().decode(Usage.self, from: $0) } ?? Usage()
        total = usage.words.values.reduce(0, +)
        folded = Dictionary(uniqueKeysWithValues: usage.words.keys.map { ($0, Lexicon.fold($0)) })
    }

    // MARK: - Learning

    /// Both words in lowercase. `previous` is nil if it isn't a known word.
    mutating func add(_ word: String, after previous: String?) {
        usage.words[word, default: 0] += 1
        total += 1
        if folded[word] == nil { folded[word] = Lexicon.fold(word) }
        if let previous { usage.pairs[previous, default: [:]][word, default: 0] += 1 }
        fade()
        isSaved = false
    }

    /// Takes back an `add`, for a correction the user undid.
    mutating func remove(_ word: String, after previous: String?) {
        guard let count = usage.words[word] else { return }
        usage.words[word] = count > 1 ? count - 1 : nil
        if count == 1 { folded[word] = nil }
        total -= 1
        if let previous, let count = usage.pairs[previous]?[word] { usage.pairs[previous]?[word] = count > 1 ? count - 1 : nil }
        isSaved = false
    }

    /// Halves the counts when there are too many, so old habits make room.
    private mutating func fade() {
        func half(_ counts: [String: Int]) -> [String: Int] { counts.compactMapValues { $0 > 1 ? $0 / 2 : nil } }
        if usage.words.count > 1000 {
            usage.words = half(usage.words)
            total = usage.words.values.reduce(0, +)
            folded = folded.filter { usage.words[$0.key] != nil }
        }
        if usage.pairs.values.reduce(0, { $0 + $1.count }) > 2000 {
            usage.pairs = usage.pairs.mapValues(half).filter { !$0.value.isEmpty }
        }
    }

    mutating func removeAll() {
        usage = Usage()
        total = 0
        folded = [:]
        isSaved = true
        defaults.removeObject(forKey: Self.key)
    }

    /// When typing pauses or the keyboard closes, rather than on each word.
    mutating func save() {
        guard !isSaved else { return }
        isSaved = true
        defaults.set(try? PropertyListEncoder().encode(usage), forKey: Self.key)
    }

    // MARK: - Suggesting

    /// The user's own words that start with `prefix`, folded.
    func words(startingWith prefix: String) -> [String] {
        folded.filter { $0.value.utf8.starts(with: prefix.utf8) }.map(\.key)
    }

    /// The words the user keeps typing after `previous`, most often first.
    func next(after previous: String) -> [String] {
        (usage.pairs[previous] ?? [:]).filter { $0.value >= Self.threshold }.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.map(\.key)
    }

    /// The place in a list for a word at `rank` there, given how the user writes.
    /// A list's word is about 0.09 / place of all words.
    func rank(_ word: String, at rank: Float, after previous: String?) -> Float {
        let word = word.lowercased()
        let general = (0.09 * Self.listWeight / rank + Float(usage.words[word] ?? 0)) / (Self.listWeight + Float(total))
        let here = previous.flatMap { usage.pairs[$0]?[word] } ?? 0
        return 0.09 / (general + Float(here) / Self.pairWeight)
    }
}
