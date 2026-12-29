import Foundation

/// Words missing from the lists that the user keeps typing: names, slang.
/// Stored on the device only, by the keyboard itself.
struct LearnedWords {
    private struct Entry: Codable { var word: String; var count: Int; var last: Date }

    private static let key = "learnedWords"
    /// Fewer could be a repeated slip.
    static let threshold = 3
    private let defaults: UserDefaults
    private var entries: [String: Entry]

    init(defaults: UserDefaults) {
        self.defaults = defaults
        entries = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([String: Entry].self, from: $0) } ?? [:]
    }

    /// Most typed first.
    var words: [(word: String, count: Int)] {
        entries.values.filter { $0.count >= Self.threshold }.sorted { ($0.count, $0.last) > ($1.count, $1.last) }.map { ($0.word, $0.count) }
    }

    func contains(_ word: String) -> Bool { entries[word.lowercased()].map { $0.count >= Self.threshold } ?? false }

    /// `startsSentence` words have a capital that isn't theirs.
    mutating func add(_ word: String, startsSentence: Bool, times: Int = 1) {
        let id = word.lowercased()
        var entry = entries[id] ?? Entry(word: startsSentence ? id : word, count: 0, last: .now)
        if !startsSentence { entry.word = word }
        entry.count += times
        entry.last = .now
        entries[id] = entry
        if entries.count > 500, let oldest = entries.min(by: { ($0.value.count >= Self.threshold ? 1 : 0, $0.value.last) < ($1.value.count >= Self.threshold ? 1 : 0, $1.value.last) }) {
            entries[oldest.key] = nil
        }
        save()
    }

    mutating func removeAll() {
        entries = [:]
        save()
    }

    private func save() { defaults.set(try? JSONEncoder().encode(entries), forKey: Self.key) }
}
