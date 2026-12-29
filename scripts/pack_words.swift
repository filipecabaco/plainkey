// Turns words/words-*.txt and pairs-*.txt into the files the keyboard reads. In Swift, so that
// it shares the keyboard's own code. After changing a word list, run:
//
//   swiftc -O KeyboardExtension/Words/Lexicon.swift scripts/pack_words.swift -parse-as-library -o /tmp/pack && /tmp/pack

import Foundation

@main enum PackWords {
    static func main() throws {
        for file in try FileManager.default.contentsOfDirectory(atPath: "words").sorted() where file.hasPrefix("words-") {
            let words = try String(contentsOfFile: "words/" + file, encoding: .utf8).split(separator: "\n").map(String.init)
            let places = Dictionary(words.enumerated().map { ($1.lowercased(), $0) }, uniquingKeysWith: min)
            var pairs = [[(place: UInt16, score: UInt8)]](repeating: [], count: words.count + 1)
            let pairsFile = "words/" + file.replacingOccurrences(of: "words-", with: "pairs-")
            for line in (try? String(contentsOfFile: pairsFile, encoding: .utf8))?.split(separator: "\n") ?? [] {
                let parts = line.split(separator: "\t", omittingEmptySubsequences: false)
                pairs[parts[0].isEmpty ? words.count : places[String(parts[0])]!] = parts[1].split(separator: " ").map {
                    let pair = $0.split(separator: ":")
                    return (UInt16(pair[0])!, UInt8(pair[1])!)
                }
            }
            let out = "KeyboardExtension/Resources/" + file.replacingOccurrences(of: ".txt", with: ".lexicon")
            try Lexicon.pack(words, pairs: pairs).write(to: URL(fileURLWithPath: out))
            print(out, words.count)
        }
    }
}
