import Foundation

/// iOS's spelling dictionaries.
protocol Speller {
    /// iOS names dictionaries it doesn't have. Those accept, or refuse, every
    /// word, so a real one must know `word`.
    func canCheck(_ language: Language, knowing word: String) -> Bool
    func isMisspelled(_ word: String, in language: Language) -> Bool
    /// The likeliest first.
    func guesses(for word: String, in language: Language) -> [String]
    func completions(of word: String, in language: Language) -> [String]
}

/// The chosen languages at once. The words before the cursor say which one
/// leads; the others still count, so mixing them needs no switching.
struct Multilingual: Sendable {
    struct Source: Sendable {
        let language: Language
        /// Empty when iOS's dictionary is all there is.
        let lexicon: Lexicon
        /// Lines of a word, a tab and the ones that often follow.
        var nextWords = Data()

        func next(after word: String) -> String? {
            guard let start = nextWords.range(of: Data("\n\(word)\t".utf8))?.upperBound else { return nil }
            return String(decoding: nextWords[start...].prefix { $0 != 10 }, as: UTF8.self)
        }
    }

    let sources: [Source]
    let layout: KeyLayout

    struct Context: Equatable {
        var main: Language
        /// False at the start of a text, where `main` is only the last language used.
        var isSure = false
        /// The word before, in lowercase; "" at the start of a sentence, nil if
        /// something else is in between.
        var previous: String?
    }

    init(sources: [Source], layout: KeyLayout) {
        self.sources = sources
        self.layout = layout
    }

    init(languages: [Language], layout: KeyLayout, bundle: Bundle) {
        self.init(sources: languages.map { language in
            let lexicon = Lexicon(resource: "words-" + language.code, bundle: bundle, accentRatio: language.accentRatio)
            let next = bundle.url(forResource: "next-" + language.code, withExtension: "txt").flatMap { try? Data(contentsOf: $0, options: .alwaysMapped) }
            return Source(language: language, lexicon: lexicon ?? Lexicon(words: []), nextWords: next ?? Data())
        }, layout: layout)
    }

    private func split(_ context: Context) -> (main: Source, sides: [Source]) {
        let main = sources.first { $0.language == context.main } ?? sources[0]
        return (main, sources.filter { $0.language != main.language })
    }

    func context(after text: String, fallback: Language) -> Context {
        var context = language(of: text, fallback: fallback)
        context.previous = previous(in: text)
        return context
    }

    /// The last word of `text`, as in `Context.previous`.
    func previous(in text: String) -> String? {
        let text = text.suffix(60)
        let end = text.lastIndex { !$0.isWhitespace || $0.isNewline }
        guard let end, !".!?".contains(text[end]), !text[end].isNewline else { return "" }
        let word = text[...end].reversed().prefix { $0.isLetter || $0 == "'" || $0 == "’" }.reversed()
        return word.isEmpty ? nil : String(word).lowercased().replacingOccurrences(of: "’", with: "'")
    }

    /// Reads the last few words, the nearest counting most.
    private func language(of text: String, fallback: Language) -> Context {
        let fallback = sources.contains { $0.language == fallback } ? fallback : sources[0].language
        if sources.count == 1 { return Context(main: fallback, isSure: true) }
        // Nothing tells whether a word is in a language without a list.
        guard sources.allSatisfy(\.language.isListed) else { return Context(main: fallback) }
        let words = text.suffix(120).lowercased().replacingOccurrences(of: "’", with: "'")
            .split { !$0.isLetter && $0 != "'" }.suffix(8).reversed().map(String.init)
        let ranks = words.map { word in sources.map { log(Double($0.lexicon.rank(of: word) ?? 60_000) + 30) } }
        for (i, source) in sources.enumerated() {
            // How much commoner the words are here than in the closest rival.
            let lead = sources.indices.filter { $0 != i }.map { rival in
                var score = 0.0, weight = 1.0
                for rank in ranks {
                    score += weight * min(max(rank[rival] - rank[i], -3), 3)
                    weight *= 0.8
                }
                return score
            }.min() ?? 0
            if lead >= 2 { return Context(main: source.language, isSure: true) }
        }
        return Context(main: fallback)
    }

    func knows(_ word: String) -> Bool {
        let word = word.lowercased().replacingOccurrences(of: "’", with: "'")
        return sources.contains { $0.lexicon.rank(of: word) != nil }
    }

    /// Words that often come next, the user's own habits first.
    func next(in context: Context, habits: Habits? = nil) -> [String] {
        // "*" has the ones for after any word.
        let source = split(context).main, word = context.previous ?? "*"
        let usual = (source.next(after: word) ?? source.next(after: "*") ?? "").split(separator: " ").map(String.init)
        guard let habits else { return usual }
        var seen = Set<String>()
        return (habits.next(after: word).map(spelling) + usual).filter { seen.insert($0.lowercased()).inserted }
    }

    /// A lowercase word with the capitals of its list: "i" → "I".
    private func spelling(of word: String) -> String {
        for source in sources { if let i = source.lexicon.rank(of: word) { return source.lexicon.word(i) } }
        return word
    }

    /// "l'" in "l'homme", when that isn't a word of its own.
    private func elision(in typed: String, _ context: Context) -> String? {
        guard sources.contains(where: { $0.language.elides && (!context.isSure || $0.language == context.main) }),
              let mark = typed.lastIndex(where: { $0 == "'" || $0 == "’" }) else { return nil }
        return String(typed[...mark])
    }

    /// The word `typed` was most likely meant to be, or nil to leave it alone.
    /// `speller` is only asked about unlisted words.
    func correction(for typed: String, in context: Context, speller: Speller) -> String? {
        if !knows(typed), let start = elision(in: typed, context) {
            // "jusqu'a" → "jusqu'à"
            for lexicon in sources.map(\.lexicon) {
                if let i = lexicon.first(spelled: Lexicon.plain(typed)), Lexicon.fold(lexicon.word(i)) == Lexicon.fold(typed) { return lexicon.word(i) }
            }
            let rest = String(typed.dropFirst(start.count))
            guard rest.count > 1 else { return nil }
            var context = context
            context.previous = nil
            return correction(for: rest, in: context, speller: speller).map { start + $0 }
        }
        let (main, sides) = split(context)
        let lower = typed.lowercased()
        let sideRank = sides.compactMap { $0.lexicon.rank(of: lower) }.min()
        /// What the other languages would change it to, the commonest first.
        let sideFixes = sides.compactMap { side -> (word: String, rank: Int, from: Source)? in
            guard case .fix(let word) = side.lexicon.verdict(on: typed, after: context.previous) else { return nil }
            return (word, side.lexicon.rank(of: word.lowercased()) ?? .max, side)
        }.sorted { $0.rank < $1.rank }

        func lacksDictionary(_ source: Source) -> Bool {
            source.language.isListed && !speller.canCheck(source.language, knowing: source.lexicon.commonWord)
        }
        func accepts(_ source: Source) -> Bool { !lacksDictionary(source) && !speller.isMisspelled(typed, in: source.language) }

        switch main.lexicon.verdict(on: typed, after: context.previous) {
        case .fine:
            // "ja" is hardly English, so at the start of a text it means "já",
            // unless it is common in another of the languages.
            if !context.isSure, let fix = sideFixes.first, fix.rank < .max / 100,
               let rank = sources.filter({ $0.language != fix.from.language }).compactMap({ $0.lexicon.rank(of: lower) }).min(),
               rank > 3000, rank > 40 * (fix.rank + 1) { return fix.word }
            return nil
        case .fix(let word):
            // "ola" is likelier "olá" than the name Ola.
            if !context.isSure, word.lowercased() == typed, let fix = sideFixes.first,
               fix.rank < main.lexicon.rank(of: typed) ?? 0 { return fix.word }
            guard let sideRank, sideRank < 3000 else { return word }
            // "so" may be English or "só" until the sentence tells. Even then
            // "has" is likelier the English word than the rare "hás".
            return context.isSure && main.lexicon.rank(of: word.lowercased()) ?? 0 < 10 * (sideRank + 1) ? word : nil
        case .unknown: break
        }
        if sides.contains(where: { $0.lexicon.verdict(on: typed) == .fine }) {
            // Far down the list are other languages' words and typos.
            if !context.isSure || sideRank.map({ $0 < 15_000 }) ?? true { return nil }
        } else if let fix = sideFixes.first {
            guard typed.count > 1 || !context.isSure else { return nil }
            // iOS knows the English "voce", but the text more likely starts with "você".
            let isObvious = !context.isSure && fix.rank < 3000
            let isWord = sources.contains {
                $0.language != fix.from.language && !(isObvious && $0.language.isListed) && accepts($0)
            }
            return isWord ? nil : fix.word
        }
        // Without a dictionary a rare word looks like a slip, so only clear slips count.
        let candidates = context.isSure ? [main] : sources
        guard !candidates.contains(where: accepts) else { return nil }
        let isBlind = candidates.contains(where: lacksDictionary)
        let plain = Lexicon.plain(typed)
        var best: (word: String, score: Float)?
        for source in [main] + sides {
            let penalty: Float = source.language == main.language ? 0 : context.isSure ? 0.8 : 0.2
            let found = source.language.isListed ? source.lexicon.closest(to: plain, after: context.previous, on: layout)
                : speller.guesses(for: typed, in: source.language).first.flatMap { guess in
                    // As good as a fairly common word.
                    Lexicon.slips(from: plain, to: Lexicon.plain(guess), on: layout).map { (guess, $0 + 1.1) }
                }
            if let found, found.1 + penalty < best?.score ?? .infinity { best = (found.0, found.1 + penalty) }
        }
        // The worst score to trust where no dictionary confirms the slip.
        let limit: Float = !isBlind ? .infinity : typed.count < 4 ? 1 : 1.8
        return best.flatMap { $0.score <= limit ? $0.word : nil }
    }

    /// The likeliest words that start with `typed`, the user's own included.
    func completions(of typed: String, in context: Context, learned: [(word: String, count: Int)], habits: Habits? = nil, speller: Speller, limit: Int = 3) -> [String] {
        if let start = elision(in: typed, context), start.count < typed.count,
           !sources.contains(where: { !$0.lexicon.completions(of: typed, limit: 1).isEmpty }) {
            let rest = String(typed.dropFirst(start.count))
            return completions(of: rest, in: context, learned: learned, habits: habits, speller: speller, limit: limit).map { start + $0 }
        }
        let (main, sides) = split(context)
        let prefix = Lexicon.fold(typed)
        func words(_ source: Source) -> [(word: String, rank: Float)] {
            guard source.language.isListed else {
                return speller.completions(of: typed, in: source.language).prefix(limit).enumerated().map { ($1, Float(50 + $0 * 200)) }
            }
            return source.lexicon.completions(of: typed, after: context.previous, limit: limit)
        }
        var found = words(main)
        func aside(_ rank: Float) -> Float { context.isSure ? rank * 6 + 300 : rank * 2 + 1 }
        found += sides.flatMap(words).map { ($0.word, aside($0.rank)) }
        found += learned.filter { Lexicon.fold($0.word).hasPrefix(prefix) && $0.word.lowercased() != typed.lowercased() }
            .map { ($0.word, 600 / Float($0.count)) }
        if let habits {
            // Their favourites may be too far down the lists to be found above.
            for word in habits.words(startingWith: prefix) where word != typed.lowercased() {
                if let i = main.lexicon.rank(of: word) {
                    found.append((main.lexicon.word(i), main.lexicon.rank(i, after: main.lexicon.followers(of: context.previous))))
                } else if let (i, side) = sides.lazy.compactMap({ side in side.lexicon.rank(of: word).map { ($0, side) } }).first {
                    found.append((side.lexicon.word(i), aside(Float(i + 1))))
                }
            }
            found = found.map { ($0.word, habits.rank($0.word, at: $0.rank, after: context.previous)) }
        }
        var seen = Set<String>()
        return Array(found.sorted { $0.rank < $1.rank }.map(\.word).filter { seen.insert($0.lowercased()).inserted }.prefix(limit))
    }

    /// Lexicons to match a swipe against, each with a handicap in the
    /// decoder's units.
    func swipeSources(in context: Context) -> [(Lexicon, CGFloat)] {
        let (main, sides) = split(context)
        return [(main.lexicon, 0)] + sides.map { ($0.lexicon, context.isSure ? 0.15 : 0.03) }
    }

    var canSwipe: Bool { sources.contains { $0.language.isListed } }
}
