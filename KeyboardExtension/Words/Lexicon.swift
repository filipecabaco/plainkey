import Foundation

/// A word list, most frequent first. It is used straight from its file, which
/// scripts/pack_words.swift makes, so opening the keyboard builds nothing and
/// iOS can drop the pages it isn't using.
///
/// In the file: the number of words, swipe entries and word pairs, `UInt32`
/// tables, `UInt16` tables, then the pairs' scores and the letters. A word is known by its place in the list.
struct Lexicon: @unchecked Sendable {
    /// See `verdict(on:)`.
    let accentRatio: Int
    let count: Int
    /// Which of a–z each word has, a bit each, to skip hopeless matches fast.
    let letters: UnsafePointer<UInt32>
    /// Keeps the memory behind the pointers.
    private let data: NSData
    /// Pairs by the first word's place; the row after the last starts sentences.
    private let wordStarts, plainStarts, swipeStarts, pairStarts: UnsafePointer<UInt32>
    /// Words by `plain` spelling, then place; and by first and last key.
    private let sorted, swipes, pairs: UnsafePointer<UInt16>
    private let pairScores, text: UnsafePointer<UInt8>

    private init(_ data: NSData, accentRatio: Int) {
        self.data = data
        self.accentRatio = accentRatio
        let header = data.bytes.assumingMemoryBound(to: UInt32.self)
        count = Int(header[0])
        wordStarts = header + 3
        plainStarts = wordStarts + count + 1
        letters = plainStarts + count + 1
        swipeStarts = letters + count
        pairStarts = swipeStarts + 26 * 26 + 1
        sorted = UnsafeRawPointer(pairStarts + count + 2).assumingMemoryBound(to: UInt16.self)
        swipes = sorted + count
        pairs = swipes + Int(header[1])
        pairScores = UnsafeRawPointer(pairs + Int(header[2])).assumingMemoryBound(to: UInt8.self)
        text = pairScores + Int(header[2])
    }

    init(words: [String], accentRatio: Int = 50) { self.init(Self.pack(words) as NSData, accentRatio: accentRatio) }

    init?(resource: String, bundle: Bundle, accentRatio: Int) {
        guard let url = bundle.url(forResource: resource, withExtension: "lexicon"),
              let data = try? NSData(contentsOf: url, options: .alwaysMapped) else { return nil }
        self.init(data, accentRatio: accentRatio)
    }

    // MARK: - Words

    func word(_ i: Int) -> String { String(decoding: bytes(wordStarts, i), as: UTF8.self) }
    /// Without case, accents and apostrophes.
    func plain(_ i: Int) -> UnsafeBufferPointer<UInt8> { bytes(plainStarts, i) }

    private func bytes(_ starts: UnsafePointer<UInt32>, _ i: Int) -> UnsafeBufferPointer<UInt8> {
        UnsafeBufferPointer(start: text + Int(starts[i]), count: Int(starts[i + 1] - starts[i]))
    }

    /// Common, but long enough to belong to this language.
    var commonWord: String { (0..<count).first { plain($0).count > 4 }.map(word) ?? "" }

    /// The place of a lowercase word.
    func rank(of lower: String) -> Int? {
        places(spelled: Self.plain(lower)).first { word($0).lowercased() == lower }
    }

    /// The commonest word with these letters, whatever its accents.
    func first(spelled plain: String) -> Int? { places(spelled: plain).first { _ in true } }

    func places(spelled plain: String) -> some Sequence<Int> {
        let length = plain.utf8.count
        // The shortest words with the prefix come first.
        return places(startingWith: plain).lazy.prefix { self.plain($0).count == length }
    }

    func places(startingWith prefix: String) -> LazyMapSequence<Range<Int>, Int> {
        let prefix = Array(prefix.utf8)
        func search(past limit: Int32) -> Int {
            var low = 0, high = count
            while low < high {
                let middle = (low + high) / 2, word = plain(Int(sorted[middle]))
                var order = memcmp(word.baseAddress!, prefix, min(word.count, prefix.count))
                if order == 0 && word.count < prefix.count { order = -1 }
                if order < limit { low = middle + 1 } else { high = middle }
            }
            return low
        }
        return (search(past: 0)..<search(past: 1)).lazy.map { Int(sorted[$0]) }
    }

    // MARK: - Word pairs

    /// The words that follow another one more often than usual.
    struct Followers {
        fileprivate(set) var places = UnsafeBufferPointer<UInt16>(start: nil, count: 0)
        fileprivate var scores: UnsafePointer<UInt8>?

        /// How much likelier a word is here, as a natural logarithm.
        func boost(of place: Int) -> Float {
            var low = 0, high = places.count
            while low < high {
                let middle = (low + high) / 2
                if places[middle] < place { low = middle + 1 } else { high = middle }
            }
            return low < places.count && places[low] == place ? Float(scores![low]) / 20 : 0
        }
    }

    /// `word` is in lowercase, "" at the start of a sentence, nil if unknown.
    func followers(of word: String?) -> Followers {
        guard let word, let row = word.isEmpty ? count : rank(of: word) else { return Followers() }
        let start = Int(pairStarts[row]), end = Int(pairStarts[row + 1])
        return Followers(places: UnsafeBufferPointer(start: pairs + start, count: end - start), scores: pairScores + start)
    }

    /// The place in the list a word would have if it were always as common as here.
    func rank(_ i: Int, after followers: Followers) -> Float { Float(i + 1) * exp(-followers.boost(of: i)) }

    /// The most frequent words that start with `typed`; accents are optional.
    func completions(of typed: String, after previous: String? = nil, limit: Int = 3) -> [(word: String, rank: Float)] {
        let prefix = Self.fold(typed), lower = typed.lowercased(), plain = Self.plain(typed)
        var found: [(place: Int, word: String, rank: Float)] = []
        func add(_ i: Int, rank: Float) {
            guard found.count < limit || rank < found[limit - 1].rank, !found.contains(where: { $0.place == i }) else { return }
            let word = word(i)
            guard word.lowercased() != lower, !prefix.contains("'") && !word.contains("'") || Self.fold(word).hasPrefix(prefix) else { return }
            found.insert((i, word, rank), at: found.firstIndex { $0.rank > rank } ?? found.count)
            if found.count > limit { found.removeLast() }
        }
        let followers = followers(of: previous)
        for i in followers.places where self.plain(Int(i)).starts(with: plain.utf8) { add(Int(i), rank: rank(Int(i), after: followers)) }
        for i in places(startingWith: plain) { add(i, rank: Float(i + 1)) }
        return found.map { ($0.word, $0.rank) }
    }

    /// The words that start on one key and end on another, a–z, for swiping.
    func words(from first: UInt8, to last: UInt8) -> some Sequence<Int> {
        let bucket = Self.bucket(first, last)
        return (Int(swipeStarts[bucket])..<Int(swipeStarts[bucket + 1])).lazy.map { Int(swipes[$0]) }
    }

    /// The keys a finger passes, without repeats: "hello" → helo.
    static func keys(_ plain: some Sequence<UInt8>) -> [UInt8] {
        plain.reduce(into: []) { if (97...122).contains($1) && $1 != $0.last { $0.append($1) } }
    }

    private static func bucket(_ first: UInt8, _ last: UInt8) -> Int { Int(first - 97) * 26 + Int(last - 97) }

    // MARK: - Spelling

    static func plain(_ s: String) -> String { fold(s).filter { $0 != "'" && $0 != "’" } }

    static func fold(_ s: String) -> String {
        let folded = s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
        guard folded.utf8.contains(where: { $0 > 127 }) else { return folded }
        // Letters of their own to Unicode, but typed without the extra mark.
        return folded.reduce(into: "") { $0 += Self.lookalikes[$1] ?? String($1) }
    }

    private static let lookalikes: [Character: String] = ["œ": "oe", "æ": "ae", "ø": "o", "ł": "l", "đ": "d", "ð": "d", "þ": "th", "ı": "i"]

    static func letters(_ bytes: some Sequence<UInt8>) -> UInt32 {
        bytes.reduce(0) { (97...122).contains($1) ? $0 | 1 << UInt32($1 - 97) : $0 }
    }

    // MARK: - File

    /// `pairs` has a row of places and scores for each word, and one for the start
    /// of a sentence.
    static func pack(_ words: [String], pairs: [[(place: UInt16, score: UInt8)]] = []) -> Data {
        precondition(words.count <= Int(UInt16.max))
        let plain = words.map { Array(Self.plain($0).utf8) }
        let sorted = words.indices.sorted { plain[$0] == plain[$1] ? $0 < $1 : plain[$0].lexicographicallyPrecedes(plain[$1]) }
        var buckets = [[UInt16]](repeating: [], count: 26 * 26)
        for (i, word) in plain.enumerated() {
            let keys = keys(word)
            if keys.count > 1 { buckets[bucket(keys[0], keys[keys.count - 1])].append(UInt16(i)) }
        }
        let texts = words.map { Array($0.utf8) } + plain
        /// Where each one starts, and the last one ends.
        func starts(_ lengths: [Int], from start: Int = 0) -> [UInt32] { lengths.reduce(into: [UInt32(start)]) { $0.append($0.last! + UInt32($1)) } }
        let wordStarts = starts(texts.prefix(words.count).map(\.count))
        let swipeStarts = starts(buckets.map(\.count))
        let pairStarts = pairs.isEmpty ? [UInt32](repeating: 0, count: words.count + 2) : starts(pairs.map(\.count))
        let wide = [UInt32(words.count), swipeStarts.last!, pairStarts.last!] + wordStarts
            + starts(plain.map(\.count), from: Int(wordStarts.last!)) + plain.map(letters) + swipeStarts + pairStarts
        let narrow = sorted.map(UInt16.init) + buckets.joined() + pairs.joined().map(\.place)
        return wide.withUnsafeBytes { Data($0) } + narrow.withUnsafeBytes { Data($0) } + Data(pairs.joined().map(\.score)) + Data(texts.joined())
    }
}
