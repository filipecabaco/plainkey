import UIKit

/// A language to type in. Built into both the app, where the user chooses
/// them, and the keyboard.
struct Language: Hashable, Identifiable {
    /// "pt". Regions share their words.
    let code: String

    var id: String { code }

    /// More would use too much memory: iOS ends keyboards that do.
    static let limit = 3

    /// With a word list, see scripts/build_wordlists.exs. The others in
    /// `accents` have only iOS's own dictionary.
    static let listed = ["en", "es", "fr", "de", "it", "pt", "nl", "cs", "da", "fi", "hu", "id", "is", "lt", "nb", "pl", "ro", "sl", "sv", "tr"]
    var isListed: Bool { Self.listed.contains(code) }

    /// Everything that can be typed here: iOS has a dictionary for it, and its
    /// letters fit on the keys.
    static let all = (listed + accents.keys.filter { !listed.contains($0) && !Self(code: $0).dictionaries.isEmpty })
        .map(Self.init).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }

    /// In its own words: "Português".
    var name: String {
        let locale = Locale(identifier: code)
        let name = locale.localizedString(forLanguageCode: code) ?? code
        return name.prefix(1).uppercased(with: locale) + name.dropFirst()
    }

    /// iOS's spelling dictionaries, in the user's order. Two are enough to
    /// accept both British and American, or European and Brazilian spelling.
    var dictionaries: [String] {
        let regions = UITextChecker.availableLanguages.filter { $0 == code || $0.hasPrefix(code + "_") }
        return Array((code == "en" ? regions.filter { ["en_US", "en_GB"].contains($0) } : regions).prefix(2))
    }

    // MARK: - Letters

    /// The letters offered by holding a key, the likeliest first.
    static func accents(of key: String, in languages: [Language]) -> [String] {
        guard let key = key.first else { return [] }
        let chosen = languages.flatMap { Self.accents[$0.code]?[key] ?? "" }
        var seen = Set<Character>()
        return (chosen + (others[key] ?? "")).filter { seen.insert($0).inserted }.prefix(8).map(String.init)
    }

    private static let accents: [String: [Character: String]] = [
        "en": [:],
        "pt": ["a": "ãáàâª", "e": "éê", "i": "í", "o": "óõôº", "u": "ú", "c": "ç"],
        "es": ["a": "áª", "e": "é", "i": "í", "o": "óº", "u": "úü", "n": "ñ"],
        "fr": ["a": "àâæ", "e": "éèêë", "i": "îï", "o": "ôœ", "u": "ùûü", "c": "ç", "y": "ÿ"],
        "de": ["a": "ä", "o": "ö", "u": "ü", "s": "ß"],
        "it": ["a": "à", "e": "èé", "i": "ì", "o": "ò", "u": "ù"],
        "nl": ["e": "éëè", "i": "ï", "o": "óö", "u": "ü", "a": "á"],
        "cs": ["a": "á", "c": "č", "d": "ď", "e": "ěé", "i": "í", "n": "ň", "o": "ó", "r": "ř", "s": "š", "t": "ť", "u": "ůú", "y": "ý", "z": "ž"],
        "da": ["a": "åæ", "o": "ø", "e": "é"],
        "fi": ["a": "äå", "o": "ö"],
        "ga": ["a": "á", "e": "é", "i": "í", "o": "ó", "u": "ú"],
        "hu": ["a": "á", "e": "é", "i": "í", "o": "óöő", "u": "úüű"],
        "id": [:],
        "is": ["a": "áæ", "d": "ð", "e": "é", "i": "í", "o": "öó", "t": "þ", "u": "ú", "y": "ý"],
        "lt": ["a": "ą", "c": "č", "e": "ėę", "i": "į", "s": "š", "u": "ųū", "z": "ž"],
        "nn": ["a": "åæ", "o": "øò", "e": "é"],
        "tr": ["i": "ıİî", "g": "ğ", "s": "ş", "c": "ç", "o": "ö", "u": "üû", "a": "â"],
        "nb": ["a": "åæ", "o": "ø", "e": "é"],
        "pl": ["a": "ą", "c": "ć", "e": "ę", "l": "ł", "n": "ń", "o": "ó", "s": "ś", "z": "żź"],
        "ro": ["a": "ăâ", "i": "î", "s": "ș", "t": "ț"],
        "sl": ["c": "č", "s": "š", "z": "ž"],
        "sv": ["a": "äå", "o": "ö", "e": "é"],
    ]

    /// For the odd name, after the chosen languages' own, and punctuation.
    private static let others: [Character: String] = [
        "a": "áàâäãåæ", "e": "éèêë", "i": "íîï", "o": "óôöõøœ", "u": "úüùû", "c": "ç", "n": "ñ", "s": "ß",
        ".": "?!…:;", ",": "'\"-",
    ]

    /// How many times commoner the accented word must be to replace the plain
    /// one when both exist. English has many real pairs (ill, I'll), and so does
    /// Turkish (mi, mı).
    var accentRatio: Int {
        switch code {
        case "en", "tr": 50
        case "it": 3
        case "es", "fr": 6
        default: 12
        }
    }

    /// "l'homme" and "dell'acqua" are two words written as one.
    var elides: Bool { ["fr", "it"].contains(code) }

    // MARK: - The user's choice

    static let settingKey = "languages"

    /// The languages chosen in the app, or until then the phone's.
    static func chosen(in settings: UserDefaults?) -> [Language] {
        guard let codes = settings?.stringArray(forKey: settingKey), !codes.isEmpty else { return Array(onPhone.prefix(limit)) }
        return codes.prefix(limit).map(Self.init)
    }

    /// The languages of the phone's keyboards, or of iOS itself. Never empty.
    static var onPhone: [Language] {
        var seen = Set<String>()
        func languages(_ ids: [String]) -> [Language] {
            ids.map { String($0.prefix { $0.isLetter }) }
                .filter { accents[$0] != nil && seen.insert($0).inserted }.map(Self.init)
        }
        let found = languages(KeyLayout.keyboards)
        if !found.isEmpty { return found }
        let preferred = languages(Locale.preferredLanguages)
        return preferred.isEmpty ? [Language(code: "en")] : preferred
    }
}

/// Where the letters are.
enum KeyLayout: String, CaseIterable, Identifiable {
    case qwerty, qwertz, azerty

    var id: Self { self }
    var name: String { rawValue.uppercased() }

    var rows: [String] {
        switch self {
        case .qwerty: ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
        case .qwertz: ["qwertzuiop", "asdfghjkl", "yxcvbnm"]
        case .azerty: ["azertyuiop", "qsdfghjklm", "wxcvbn'"]
        }
    }

    static let settingKey = "keyLayout"

    /// The one chosen in the app, or the usual one for the first language.
    static func chosen(in settings: UserDefaults?, for languages: [Language]) -> KeyLayout {
        settings?.string(forKey: settingKey).flatMap(Self.init) ?? usual(for: languages)
    }

    static func usual(for languages: [Language]) -> KeyLayout {
        guard let code = languages.first?.code else { return .qwerty }
        // The phone's own keyboard for it, as in "de_DE@sw=QWERTZ;hw=Automatic".
        if let keyboard = keyboards.first(where: { $0.hasPrefix(code + "_") }),
           let layout = allCases.first(where: { keyboard.uppercased().contains("SW=" + $0.name) }) { return layout }
        return switch code {
        case "fr": .azerty
        case "de", "cs", "hu", "sl": .qwertz
        default: .qwerty
        }
    }

    /// iOS lists the keyboards in use here, once there is more than its default.
    static var keyboards: [String] { UserDefaults.standard.stringArray(forKey: "AppleKeyboards") ?? [] }
}
