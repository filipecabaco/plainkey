import Foundation

/// Unicode 16.0 emoji without skin tones, from `Resources/emoji.txt` (see scripts/build_emoji.exs).
struct EmojiCatalog {
    struct Category {
        let name: String
        var emoji: [String] = []
    }

    private(set) var categories: [Category] = []
    /// Each emoji with its line in the files of names.
    private var lines: [(emoji: String, line: Int)] = []

    /// Read when the panel first opens.
    static let shared = EmojiCatalog(bundle: .main)

    init(bundle: Bundle) {
        guard let url = bundle.url(forResource: "emoji", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return }
        var count = 0
        for line in text.split(separator: "\n") {
            if line.hasPrefix("# ") {
                categories.append(Category(name: String(line.dropFirst(2))))
                continue
            }
            defer { count += 1 }
            let parts = line.split(separator: "\t")
            guard parts.count == 2, !categories.isEmpty, Self.canShow(version: String(parts[1])) else { continue }
            categories[categories.count - 1].emoji.append(String(parts[0]))
            lines.append((String(parts[0]), count))
        }
    }

    /// Older systems draw newer emoji as an empty box.
    private static func canShow(version: String) -> Bool {
        switch version {
        case "15.1": if #available(iOS 17.4, *) { return true } else { return false }
        case "16.0": if #available(iOS 18.4, *) { return true } else { return false }
        default: return true
        }
    }

    /// Go first among equal matches: ❤️ before 🩷 for "heart".
    private static let common = Set("😀😂❤️👍🙏🔥🎉😉🤔😍👋✅😢😡🤯🥰😎🤝👏💯⭐💡❓❗😴🤢🥺😱🤗🙌💪👀🌍☀️🌧️❄️🎵📷💻📱🚗✈️🏠🍕☕🍎⚽🎮📚💰⏰📅🔔📌✏️🗑️💬😭🤣😜👌✌️🤞💕🎁🏆🎈🌈🐶🐱🍺🌹🎂".map(String.init))

    /// Every word must begin a name or keyword in one of the languages. Whole
    /// names come first.
    func search(_ query: String, in languages: [EmojiNames]) -> [String] {
        let words = Lexicon.fold(query)
            .split { !$0.isLetter && !$0.isNumber }.map { " \($0)" }
        guard !words.isEmpty else { return [] }
        func ranked(_ penalty: (EmojiNames.Entry) -> Int?) -> [String] {
            lines.compactMap { emoji, line -> (Int, Int, Int, String)? in
                let best = languages.compactMap { language in
                    language.entries[safe: line].flatMap { entry in penalty(entry).map { ($0, entry.names.utf8.count) } }
                }.min { $0 < $1 }
                return best.map { ($0.0, $0.1 - (Self.common.contains(emoji) ? 1000 : 0), line, emoji) }
            }
            .sorted { ($0.0, $0.1, $0.2) < ($1.0, $1.1, $1.2) }
            .map(\.3)
        }
        let found = ranked { entry in
            var total = 0
            for word in words {
                if entry.names.contains(word + " ") {
                } else if entry.keywords.contains(word + " ") { total += 1
                } else if entry.names.contains(word) { total += 2
                } else if entry.keywords.contains(word) { total += 3
                } else { return nil }
            }
            return total
        }
        guard found.isEmpty, words.count == 1, words[0].count > 3 else { return found }
        // Probably a typo: letters missing from a word that begins alike.
        let typed = String(words[0].dropFirst())
        return ranked { entry in
            entry.names.split(separator: " ").compactMap { Fuzzy.penalty(typed, String($0)) }.min().flatMap { $0 < 40 ? $0 : nil }
        }
    }
}

/// What the emoji are called in one language, from `Resources/emoji-*.txt`.
struct EmojiNames {
    struct Entry {
        /// Lowercase words without accents, each with a space on both sides.
        let names, keywords: String
    }

    let entries: [Entry]

    init?(language: Language, bundle: Bundle) {
        guard let url = bundle.url(forResource: "emoji-" + language.code, withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        entries = text.split(separator: "\n").map { line in
            let parts = line.split(separator: "\t", omittingEmptySubsequences: false)
            return Entry(names: " \(parts[0]) ", keywords: " \(parts.last!) ")
        }
    }
}

/// How often each emoji was typed. Stays in the keyboard's own storage.
enum EmojiUsage {
    private static let key = "emojiUsage"

    /// Emoji to [times typed, when last typed].
    private static func load(_ defaults: UserDefaults) -> [String: [Double]] {
        defaults.dictionary(forKey: key) as? [String: [Double]] ?? [:]
    }

    static func record(_ emoji: String, in defaults: UserDefaults) {
        var usage = load(defaults)
        usage[emoji] = [(usage[emoji]?.first ?? 0) + 1, Date().timeIntervalSince1970]
        defaults.set(usage, forKey: key)
    }

    /// Most typed first; the latest wins a tie.
    static func top(_ limit: Int, in defaults: UserDefaults) -> [String] {
        load(defaults).sorted { $1.value.lexicographicallyPrecedes($0.value) }.prefix(max(limit, 0)).map(\.key)
    }
}

extension Collection {
    subscript(safe index: Index) -> Element? { indices.contains(index) ? self[index] : nil }
}
