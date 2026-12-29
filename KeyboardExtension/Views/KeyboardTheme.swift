import UIKit

/// Plainkey design tokens: match the system keyboard.
///
/// The system draws the backdrop, letters are regular-weight, icons are SF
/// Symbols, and the accent appears only on an action return key (Go,
/// Search, …), as it does on iOS.
enum KeyboardTheme {

    // MARK: Metrics

    /// The iPad's small floating keyboard uses the phone's.
    enum Size {
        case phone, pad, padLandscape

        /// Of the letters, compared to the phone's.
        var scale: CGFloat {
            switch self {
            case .phone: return 1
            case .pad: return 1.16
            case .padLandscape: return 1.28
            }
        }

        /// Row height and the gap below it.
        func row(count: CGFloat) -> (height: CGFloat, gap: CGFloat) {
            switch self {
            case .phone: return count > 5 ? (37, 8) : (43, 11)
            case .pad: return count > 5 ? (48, 9) : (56, 10)
            case .padLandscape: return count > 5 ? (50, 9) : count > 4 ? (60, 11) : (68, 12)
            }
        }

        /// Columns of emoji. The half shows there is more.
        var emojiColumns: CGFloat {
            switch self {
            case .phone: return 7.5
            case .pad: return 12.5
            case .padLandscape: return 16.5
            }
        }
    }

    static var size = Size.phone { didSet { if size != oldValue { KeyStyle.all = .init(scale: size.scale) } } }

    static var keySpacing: CGFloat { size == .phone ? 6 : 10 }
    static var sidePadding: CGFloat { size == .phone ? 20 / 3 : 10 }
    static let barHeight: CGFloat = 44
    /// The bar's contents sit this much above its middle.
    static let barLift: CGFloat = 2.7

    static var keyCornerRadius: CGFloat {
        if #available(iOS 26, *) { return size == .phone ? 8.5 : 11 }
        return 5
    }

    // MARK: Type

    /// Measured from the system keyboard. Lowercase is centered on the body of
    /// the letter, and everything else on the height of a capital, a bit high.
    struct KeyStyle {
        let font: UIFont
        let lift: CGFloat

        /// Made once per size, as keys ask for them on every shift.
        struct All {
            let lowercase, capital, low, bullet, word, edge: KeyStyle

            init(scale: CGFloat) {
                func style(_ size: CGFloat, _ lift: CGFloat, font: (CGFloat) -> UIFont = { .systemFont(ofSize: $0) }) -> KeyStyle {
                    KeyStyle(font: font(size * scale), lift: lift * scale)
                }
                lowercase = style(25, 2.7)
                capital = style(21.6, 1.5, font: raised)
                // These hang from the baseline.
                low = style(21.6, -1.5)
                bullet = style(37, 4)
                word = style(18, 1)
                edge = style(14.5, 0.5)
            }
        }

        fileprivate(set) static var all = All(scale: 1)
        /// "#+=" and "123" where shift goes.
        static var edge: KeyStyle { all.edge }

        static func of(_ title: String) -> KeyStyle {
            guard title.count == 1, let character = title.first else { return all.word }
            if ".,:_".contains(character) { return all.low }
            return character == "•" ? all.bullet : character.isLowercase ? all.lowercase : all.capital
        }

        /// With the brackets, dashes and colons that line up with capitals.
        private static func raised(_ size: CGFloat) -> UIFont {
            let font = UIFont.systemFont(ofSize: size)
            return UIFont(descriptor: font.fontDescriptor.addingAttributes([.featureSettings: [[
                UIFontDescriptor.FeatureKey.type: kCaseSensitiveLayoutType,
                UIFontDescriptor.FeatureKey.selector: kCaseSensitiveLayoutOnSelector,
            ]]]), size: size)
        }
    }

    static func symbolLift(for key: String) -> CGFloat {
        switch key {
        case "⇧": return -0.5
        case "⌫": return -0.7
        case "☺": return 0.5
        case "↵": return 0.3
        default: return 0
        }
    }

    // MARK: Colors

    /// Practically clear, so the system backdrop shows through. Not fully
    /// clear, because a keyboard gets no touches on fully clear pixels.
    static let background = UIColor(white: 0.5, alpha: 0.005)

    static let key = dynamic(light: .white, dark: UIColor(white: 1, alpha: 0.24))
    static let keyPressed = dynamic(light: UIColor(white: 0.72, alpha: 1), dark: UIColor(white: 1, alpha: 0.42))

    /// The enlarged letter over a pressed key. Opaque, as it covers other keys.
    static let callout = dynamic(light: .white, dark: UIColor(white: 0.42, alpha: 1))
    static let trail = dynamic(light: UIColor(white: 0.35, alpha: 0.45), dark: UIColor(white: 1, alpha: 0.5))

    /// Shift, delete, return, 123. iOS 26 draws these like letter keys;
    /// earlier versions draw them darker.
    static var keyFunction: UIColor {
        if #available(iOS 26, *) { return key }
        return dynamic(light: UIColor(red: 0.67, green: 0.69, blue: 0.73, alpha: 1), dark: UIColor(white: 1, alpha: 0.12))
    }

    private static func dynamic(light: UIColor, dark: UIColor) -> UIColor {
        UIColor { $0.userInterfaceStyle == .dark ? dark : light }
    }

    // MARK: Keys

    static func isFunction(_ key: String) -> Bool {
        switch key {
        case "⌫", "↵", "⇧", "123", "ABC", "#+=", "☺", "🌐", "‹", "›", "{}": return true
        default: return false
        }
    }

    static func symbolName(for key: String) -> String? {
        switch key {
        case "⌫": return "delete.left"
        case "↵": return "return"
        case "⇧": return "shift"
        case "☺": return "face.smiling"
        case "🌐": return "globe"
        case "‹": return "chevron.left"
        case "›": return "chevron.right"
        default: return nil
        }
    }

    /// What VoiceOver reads for keys drawn as a symbol.
    static func spokenName(for key: String) -> String {
        switch key {
        case "⌫": return "Delete"
        case "↵": return "Return"
        case "⇧": return "Shift"
        case "␣": return "Space"
        case "123": return "Numbers"
        case "#+=": return "Symbols"
        case "ABC": return "Letters"
        case "☺": return "Emoji"
        case "🌐": return "Next keyboard"
        case "{}": return "Code keys"
        case "‹": return "Previous page"
        case "›": return "Next page"
        default: return key
        }
    }
}

extension UIScrollView {
    /// iOS 26 blurs content near the edges, meant for bars that float over it.
    /// Here it only smears the first row.
    func hideEdgeEffects() {
        guard #available(iOS 26, *) else { return }
        for effect in [topEdgeEffect, bottomEdgeEffect, leftEdgeEffect, rightEdgeEffect] { effect.isHidden = true }
    }
}
