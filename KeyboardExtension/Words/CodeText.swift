import Foundation

enum CodeText {
    /// Matches code syntax, not single words: "let me know", "class starts"
    /// and "see you; bye" are prose.
    static func looksLikeCode(_ text: String) -> Bool {
        let patterns = [
            #"\b(let|var|const)\s+\w+\s*(:\s*\w+\s*)?="#,
            #"\b(func|def|function)\s+\w+\s*\("#,
            #"[{};]\s*\n"#,
            #"===?|=>|console\.log|<html|<\?php|^#!/"#,
        ]
        return patterns.contains { text.range(of: $0, options: .regularExpression) != nil }
    }
}
