/// The extra keys, one tab for each set or code language.
enum ExtraTab: Equatable {
    case numbers, math, symbols, language(CodeLanguage)

    /// Those turned on in the app, in the order the bar shows them.
    static func chosen(_ isOn: (Setting<Bool>) -> Bool) -> [ExtraTab] {
        (isOn(.numberKeys) ? [.numbers] : []) + (isOn(.mathKeys) ? [.math] : [])
            + (isOn(.codeKeys) ? [.symbols] + CodeLanguage.allCases.filter { isOn($0.setting) }.map(ExtraTab.language) : [])
    }

    /// For remembering which one was open.
    var id: String {
        switch self {
        case .numbers: "numbers"
        case .math: "math"
        case .symbols: "symbols"
        case .language(let language): language.rawValue
        }
    }

    var title: String {
        switch self {
        case .numbers: "Numbers"
        case .math: "Math"
        case .symbols: "Symbols"
        case .language(let language): language.shortName
        }
    }

    /// Its letters come without corrections, and with keywords in the bar.
    /// The other tabs are for use while writing.
    var isCode: Bool {
        switch self {
        case .numbers, .math, .language(.markdown): false
        case .symbols, .language: true
        }
    }

    /// Pages of four rows.
    var pages: [[[String]]] {
        switch self {
        case .numbers: [Self.numberPad]
        case .math: Self.mathKeys.map { [Array("1234567890").map(String.init)] + $0.map { $0.map(String.init) } + [Self.lastRow] }
        case .symbols: Self.pages(of: Self.codeSymbols)
        case .language(let language): Self.pages(of: language.keywords)
        }
    }

    /// The arrows go through the pages of all tabs.
    private static let lastRow = ["ABC", "‹", "›", "␣", "⌫", "↵"]

    /// In the order of a calculator, with the signs that spreadsheets accept.
    private static let numberPad = [
        ["(", ")", "7", "8", "9", "⌫"],
        ["+", "-", "4", "5", "6", "%"],
        ["*", "/", "1", "2", "3", "="],
        ["ABC", "␣", ",", "0", ".", "↵"],
    ]

    /// Two rows of ten for each page, below the digits. The most used first.
    private static let mathKeys: [[String]] = [
        ["+−×÷=±≠≈≤≥", "().,²³√π°½"],
        ["<>∞∑∏∫∂∝·∴", "¼¾⅓¹⁻₁₂₃′‰"],
        ["αβγδεηθλμρ", "στφψωΔΣΦΨΩ"],
        ["→⇒⇔∈∉⊂∪∩∅∀", "∃∧∨¬⊥∥∠ℕℤℝ"],
    ]

    private static let codeSymbols = ["{", "}", "(", ")", "=", "[", "]", "<", ">", ";", ":", ".", ",", "\"", "'", "+", "-", "*", "/", "%", "!", "?", "&", "|", "_", "#", "$", "@", "\\", "`"]

    /// Three rows of five to a page.
    private static func pages(of keys: [String]) -> [[[String]]] {
        let rows = stride(from: 0, to: keys.count, by: 5).map { start in
            let row = Array(keys[start..<min(start + 5, keys.count)])
            return row + Array(repeating: "", count: 5 - row.count)
        }
        return stride(from: 0, to: rows.count, by: 3).map { Array(rows[$0..<min($0 + 3, rows.count)]) + [lastRow] }
    }
}
