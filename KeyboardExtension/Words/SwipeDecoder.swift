import CoreGraphics
import Foundation

/// Turns the path of a finger over the letter keys into words.
///
/// Every word whose first and last keys are near the ends of the path is
/// scored by how far the path strays from the line through the word's keys,
/// plus a penalty for rare words.
struct SwipeDecoder {
    /// Each with a handicap added to its words' scores.
    let sources: [(lexicon: Lexicon, handicap: CGFloat)]
    /// Centers of the a–z keys, in the same coordinates as the path.
    let keyCenters: [Character: CGPoint]
    let keyWidth: CGFloat

    /// See `Multilingual.Context`.
    var previous: String?

    private static let samples = 32
    /// How much one e-fold of word rank weighs against distance in key widths.
    var rarityWeight: CGFloat = 0.07

    func words(for path: [CGPoint], limit: Int = 4) -> [String] {
        var seen = Set<String>()
        let all = sources.flatMap { source in matches(for: path, in: source.lexicon, limit: limit).map { ($0.score + source.handicap, $0.word) } }
        return Array(all.sorted { $0.0 < $1.0 }.map(\.1).filter { seen.insert($0.lowercased()).inserted }.prefix(limit))
    }

    private func matches(for path: [CGPoint], in lexicon: Lexicon, limit: Int) -> [(score: CGFloat, word: String)] {
        guard let start = path.first, let end = path.last else { return [] }
        var centers = [CGPoint?](repeating: nil, count: 128)
        for (key, center) in keyCenters {
            if let ascii = key.asciiValue { centers[Int(ascii)] = center }
        }
        func near(_ p: CGPoint) -> [UInt8] {
            (97...122).filter { centers[Int($0)].map { distance($0, p) < 1.7 * keyWidth } ?? false }
        }
        let gesture = Self.resample(path)
        let length = Self.length(path)
        let followers = lexicon.followers(of: previous)
        var best: [(score: CGFloat, index: Int)] = []

        for first in near(start) {
            for last in near(end) {
                for index in lexicon.words(from: first, to: last) {
                    let line = Lexicon.keys(lexicon.plain(index)).compactMap { centers[Int($0)] }
                    guard abs(Self.length(line) - length) < 0.35 * length + 1.5 * keyWidth else { continue }
                    let rarity = (Self.log(CGFloat(index) + 10) - CGFloat(followers.boost(of: index))) * rarityWeight
                    let cutoff = best.count == limit ? best[limit - 1].score : .infinity
                    guard rarity < cutoff else { continue }
                    let ideal = Self.resample(line)
                    var sum: CGFloat = 0
                    for i in 0..<Self.samples { sum += distance(gesture[i], ideal[i]) }
                    // The ends are where the finger aims best, so they count extra.
                    let ends = distance(gesture[0], ideal[0]) + distance(gesture[Self.samples - 1], ideal[Self.samples - 1])
                    let score = (sum / CGFloat(Self.samples) + 0.15 * ends) / keyWidth + rarity
                    guard score < cutoff else { continue }
                    best.insert((score, index), at: best.firstIndex { $0.score > score } ?? best.count)
                    if best.count > limit { best.removeLast() }
                }
            }
        }
        return best.map { ($0.score, lexicon.word($0.index)) }
    }

    static func length(_ points: [CGPoint]) -> CGFloat {
        zip(points, points.dropFirst()).reduce(0) { $0 + distance($1.0, $1.1) }
    }

    private static func log(_ x: CGFloat) -> CGFloat { CGFloat(Foundation.log(Double(x))) }

    /// `samples` points spaced evenly along the path.
    private static func resample(_ points: [CGPoint]) -> [CGPoint] {
        let step = length(points) / CGFloat(samples - 1)
        guard step > 0, step.isFinite, points.count > 1 else { return Array(repeating: points.first ?? .zero, count: samples) }
        var result = [points[0]]
        result.reserveCapacity(samples)
        var travelled: CGFloat = 0
        for (a, b) in zip(points, points.dropFirst()) {
            let segment = distance(a, b)
            guard segment > 0 else { continue }
            while result.count < samples - 1, CGFloat(result.count) * step <= travelled + segment {
                let t = (CGFloat(result.count) * step - travelled) / segment
                result.append(CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
            }
            travelled += segment
        }
        while result.count < samples { result.append(points[points.count - 1]) }
        return result
    }
}

private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }
