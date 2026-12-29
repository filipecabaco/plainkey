import CoreGraphics
import Foundation

/// Which letter a tap near the edge of a key was meant for. The middle of a
/// key always types that key; towards the edges, letters that continue the
/// word get some of their neighbours' room.
struct TouchModel {
    /// How far taps land from the middle of the key they aim for.
    static let spread = CGSize(width: 8, height: 7)

    /// `chances` are for a–z, see `Multilingual.nextLetters`.
    static func letter(at point: CGPoint, nearest: UInt8, keys: [(letter: UInt8, frame: CGRect)], chances: @autoclosure () -> [Double]) -> UInt8 {
        guard let key = keys.first(where: { $0.letter == nearest })?.frame,
              !key.insetBy(dx: key.width / 4, dy: key.height / 4).contains(point) else { return nearest }
        let chances = chances()
        func cost(_ letter: UInt8, _ frame: CGRect) -> Double {
            let x = (point.x - frame.midX) / spread.width, y = (point.y - frame.midY) / spread.height
            return (x * x + y * y) / 2 - log(chances[Int(letter) - 97])
        }
        return keys.filter { key.insetBy(dx: -key.width, dy: -key.height).intersects($0.frame) }
            .min { cost($0.letter, $0.frame) < cost($1.letter, $1.frame) }?.letter ?? nearest
    }
}

extension Lexicon {
    /// How common the words are that go on with each letter, a–z.
    func nextLetters(after prefix: String, previous: String? = nil) -> [Double] {
        let length = prefix.utf8.count
        var weights = [Double](repeating: 0, count: 26)
        func count(_ i: Int, times: Double) {
            let word = plain(i)
            guard word.count > length, (97...122).contains(word[length]) else { return }
            weights[Int(word[length]) - 97] += times / Double(i + 30)
        }
        if prefix.isEmpty { (0..<min(3000, self.count)).forEach { count($0, times: 1) } } else { places(startingWith: prefix).forEach { count($0, times: 1) } }
        let followers = followers(of: previous)
        for i in followers.places where plain(Int(i)).starts(with: prefix.utf8) { count(Int(i), times: exp(Double(followers.boost(of: Int(i)))) - 1) }
        return weights
    }
}

extension Multilingual {
    /// The chance of each letter, a–z, after the start of a word.
    func nextLetters(after typed: String, in context: Context) -> [Double] {
        let prefix = Lexicon.plain(typed)
        var weights = [Double](repeating: 0, count: 26)
        for source in sources {
            let share = source.language == context.main ? 1 : context.isSure ? 0.1 : 0.5
            for (i, weight) in source.lexicon.nextLetters(after: prefix, previous: context.previous).enumerated() { weights[i] += weight * share }
        }
        // Names and new words need every letter, so none is ever unlikely.
        let total = weights.reduce(0, +), floor = 0.2 / 26
        return weights.map { total > 0 ? 0.8 * $0 / total + floor : 1.0 / 26 }
    }
}
