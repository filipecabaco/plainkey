/// Emoji for faces typed with punctuation, such as :) and <3.
enum Emoticons {
    /// Up to three each, the closest first.
    private static let emoji: [String: [String]] = {
        let groups: [([String], [String])] = [
            ([":)", ":-)", "=)"], ["🙂", "😊", "😀"]),
            ([":D", ":-D", "=D"], ["😃", "😄", "😁"]),
            ([";)", ";-)"], ["😉", "😜", "😏"]),
            ([":(", ":-(", "=("], ["🙁", "😞", "😢"]),
            ([":'(", ";("], ["😢", "😭", "🥺"]),
            ([":')"], ["🥲", "😂", "🥹"]),
            ([":P", ":p", ":-P", ":-p"], ["😛", "😜", "😋"]),
            ([";P", ";p"], ["😜", "🤪", "😝"]),
            ([":O", ":o", ":-O", ":-o"], ["😮", "😲", "😱"]),
            ([":*", ":-*"], ["😘", "😗", "💋"]),
            ([":/", ":-/", ":\\", ":-\\"], ["😕", "🫤", "🤔"]),
            ([":|", ":-|"], ["😐", "😑", "😶"]),
            ([":3"], ["😺", "😊", "🥰"]),
            ([":$"], ["😳", "😊", "🙈"]),
            ([">:(", ">:-("], ["😠", "😡", "🤬"]),
            ([">:)", ">:-)"], ["😈", "😏", "👿"]),
            (["O:)", "o:)", "O:-)", "o:-)"], ["😇", "👼", "😊"]),
            (["XD", "xD", "Xd", "xd"], ["😆", "😂", "🤣"]),
            (["B)", "B-)", "8-)"], ["😎", "🕶️", "🤓"]),
            (["<3"], ["❤️", "🥰", "💕"]),
            (["</3"], ["💔", "😢", "😞"]),
            (["^^", "^_^"], ["😊", "😄", "☺️"]),
            (["-_-"], ["😑", "😒", "🙄"]),
            (["T_T", ";_;"], ["😭", "😢", "🥺"]),
            (["o_O", "O_o", "o_o", "O_O"], ["😳", "🤨", "😲"]),
            (["\\o/"], ["🙌", "🎉", "🥳"]),
        ]
        return Dictionary(groups.flatMap { faces, emoji in faces.map { ($0, emoji) } }, uniquingKeysWith: { first, _ in first })
    }()

    static var all: [String: [String]] { emoji }
    private static let longest = emoji.keys.map(\.count).max() ?? 0

    /// The one that `text` ends with, as it was typed, and its emoji.
    static func match(atEndOf text: String) -> (typed: String, emoji: [String])? {
        // Some apps curl the apostrophe.
        let tail = text.suffix(longest + 1).map { $0 == "’" ? "'" : $0 }
        // The longest first: >:( also ends with :(
        for count in stride(from: min(longest, tail.count), to: 1, by: -1) {
            let typed = String(tail.suffix(count))
            if let found = emoji[typed], canFollow(tail.dropLast(count).last, typed) { return (typed, found) }
        }
        return nil
    }

    /// Mostly only a space: "https:/", "(x=)" and "10:3" are no faces. But
    /// "hello:)" is one, as punctuation takes back the space of a suggestion.
    private static func canFollow(_ before: Character?, _ typed: String) -> Bool {
        guard let before, !before.isWhitespace else { return true }
        if before.isLetter { return ":;".contains(typed.first!) && ![":/", ":\\", ":3"].contains(typed) }
        return ".,!?".contains(before) || !before.isASCII && !before.isNumber
    }
}
