import Foundation

extension Lexicon {
    enum Verdict: Equatable { case fine, fix(String), unknown }

    /// Looks `typed` up, giving back missing accents, apostrophes and capitals.
    func verdict(on typed: String, after previous: String? = nil) -> Verdict {
        let lower = typed.lowercased().replacingOccurrences(of: "’", with: "'")
        let plain = Self.plain(lower)
        let known = rank(of: lower)
        // Same letters without accents or apostrophes: "voce" → "você".
        let followers = followers(of: previous)
        if lower == plain, let best = places(spelled: plain).min(by: { rank($0, after: followers) < rank($1, after: followers) }), best != known {
            guard let known else { return .fix(word(best)) }
            // Both exist ("esta", "está"): only when the typed one is rare
            // enough to be a misspelling. English has more real pairs (ill, I'll).
            return rank(known, after: followers) >= Float(accentRatio) * rank(best, after: followers) ? .fix(word(best)) : .fine
        }
        // "i" → "I"
        if let known {
            let word = self.word(known)
            return word.lowercased() == word || typed != lower ? .fine : .fix(word)
        }
        // Accents and apostrophes take effort, so they are deliberate.
        return lower == plain ? .unknown : .fine
    }

    /// The likeliest word a slip or two away. A lower score is a better match.
    func closest(to plain: String, after previous: String? = nil, on layout: KeyLayout) -> (word: String, score: Float)? {
        let from = Array(plain.utf8)
        guard from.count >= 3, from.allSatisfy({ (97...122).contains($0) }) else { return nil }
        // One slip in a short word, two in a long one.
        let budget: Float = from.count < 8 ? 1.4 : 2.2
        let rarest = from.count == 3 ? 1500 : from.count == 4 ? 6000 : count
        var best: (index: Int, score: Float)?
        let has = Self.letters(from)
        let near = layout.neighbors, followers = followers(of: previous)
        for i in 0..<min(rarest, count) {
            // Every letter that only one of them has costs a slip.
            let extra = max((has & ~letters[i]).nonzeroBitCount, (letters[i] & ~has).nonzeroBitCount)
            guard 0.7 * Float(extra) <= budget else { continue }
            let to = self.plain(i)
            guard to.count >= 3, abs(to.count - from.count) <= (from.count < 8 ? 1 : 2),
                  to[0] == from[0] || to[0] == from[1] || to[1] == from[0] || near.contains(to[0], from[0]) else { continue }
            let rarity = 0.15 * Float(log(Double(i + 2))) - 0.15 * followers.boost(of: i)
            let limit = min(budget, (best?.score ?? .infinity) - rarity)
            guard limit > 0, let cost = Self.typoCost(from, to, near: near, limit: limit) else { continue }
            best = (i, cost + rarity)
        }
        return best.map { (word($0.index), $0.score) }
    }

    /// What it takes to get from one word to the other, or nil if they are too
    /// different for that.
    static func slips(from: String, to: String, on layout: KeyLayout) -> Float? {
        let from = Array(from.utf8), to = Array(to.utf8)
        guard from.count > 1, !to.isEmpty else { return nil }
        return to.withUnsafeBufferPointer { typoCost(from, $0, near: layout.neighbors, limit: from.count < 8 ? 1.4 : 2.2) }
    }

    /// Edit distance where likely slips on a phone cost less. nil over `limit`.
    private static func typoCost(_ a: [UInt8], _ b: UnsafeBufferPointer<UInt8>, near: KeyNeighbors, limit: Float) -> Float? {
        var beforePrevious = [Float](repeating: 0, count: b.count + 1)
        var previous = (0...b.count).map(Float.init)
        var row = previous
        for i in 1...a.count {
            row[0] = Float(i)
            var smallest = row[0]
            for j in 1...b.count {
                let same = a[i - 1] == b[j - 1]
                var cost = previous[j - 1] + (same ? 0 : near.contains(a[i - 1], b[j - 1]) ? 0.7 : 1.4)
                // A letter too many or too few; cheaper when it's a double letter.
                cost = min(cost, previous[j] + (i > 1 && a[i - 1] == a[i - 2] ? 0.7 : 1))
                // Leaving off the end is likelier than missing two keys: "eigh" isn't "with".
                let isEnd = i == a.count && j == b.count
                cost = min(cost, row[j - 1] + (j > 1 && b[j - 1] == b[j - 2] ? 0.5 : isEnd ? 0.8 : 1))
                if i > 1, j > 1, a[i - 1] == b[j - 2], a[i - 2] == b[j - 1] { cost = min(cost, beforePrevious[j - 2] + 0.6) }
                row[j] = cost
                smallest = min(smallest, cost)
            }
            if smallest > limit { return nil }
            (beforePrevious, previous, row) = (previous, row, beforePrevious)
        }
        return previous[b.count] <= limit ? previous[b.count] : nil
    }
}

/// Which letter keys touch each other.
struct KeyNeighbors {
    private let table: [Bool]

    init(_ layout: KeyLayout) {
        var at = [Int: (Float, Float)]()
        for (y, row) in layout.rows.enumerated() {
            // Short rows are centered on the ten columns; shift moves the last one along.
            let inset: Float = y == 2 ? 1.5 : Float(10 - row.count) / 2
            for (x, c) in row.utf8.enumerated() where (97...122).contains(c) { at[Int(c) - 97] = (Float(x) + inset, Float(y)) }
        }
        var table = [Bool](repeating: false, count: 26 * 26)
        for (a, p) in at { for (b, q) in at where a != b { table[a * 26 + b] = abs(p.0 - q.0) <= 1 && abs(p.1 - q.1) <= 1 } }
        self.table = table
    }

    func contains(_ a: UInt8, _ b: UInt8) -> Bool {
        guard (97...122).contains(a), (97...122).contains(b) else { return false }
        return table[(Int(a) - 97) * 26 + Int(b) - 97]
    }
}

extension KeyLayout {
    private static let allNeighbors = Dictionary(uniqueKeysWithValues: allCases.map { ($0, KeyNeighbors($0)) })
    var neighbors: KeyNeighbors { Self.allNeighbors[self]! }
}
