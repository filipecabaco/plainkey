import Foundation

/// What the user can set. The app writes these to the App Group and the
/// keyboard reads them when it opens. `Language` and `KeyLayout` keep their own.
struct Setting<Value> {
    let key: String
    /// Until the user changes it.
    let usual: Value

    init(_ key: String, usual: Value) {
        self.key = key
        self.usual = usual
    }
}

extension Setting where Value == Bool {
    static var numberRow: Self { .init("numberRow", usual: false) }
    /// A comma and a period beside the space bar.
    static var punctuationKeys: Self { .init("punctuationKeys", usual: false) }
    /// An @ beside the space bar in every field with letters, not only for email.
    static var atKey: Self { .init("atKey", usual: false) }
    /// Off: sentences, "i" and names stay the way they were typed.
    static var autoCapitalization: Self { .init("autoCapitalization", usual: true) }
    static var showsDictation: Self { .init("showsDictation", usual: true) }
    /// Sliding over the letters moves the cursor instead of typing words.
    static var swipeMovesCursor: Self { .init("swipeMovesCursor", usual: false) }
    /// Empty messages open on the emoji.
    static var startsWithEmoji: Self { .init("startsWithEmoji", usual: false) }
    /// The bar offers emoji for :) and other faces. See `Emoticons`.
    static var emoticons: Self { .init("emoticons", usual: false) }
    /// The extra keys, a set each. See `ExtraTab`.
    static var numberKeys: Self { .init("numberKeys", usual: false) }
    static var mathKeys: Self { .init("mathKeys", usual: false) }
    /// The key is from when this was called the programmer keyboard.
    static var codeKeys: Self { .init("programmerKeyboard", usual: false) }
}

extension Setting where Value == Int {
    /// How many emoji the "Most used" section has; 0 hides it.
    static var mostUsedEmoji: Self { .init("mostUsedEmoji", usual: 10) }
}

extension Setting where Value == Double {
    /// When the user last asked the keyboard to forget what it learned. The
    /// app can only ask: it can't reach the keyboard's own storage.
    static var forgetWordsAt: Self { .init("forgetWordsAt", usual: 0) }
}

extension UserDefaults {
    /// Settings, in the App Group.
    static let shared = UserDefaults(suiteName: Bundle.main.object(forInfoDictionaryKey: "AppGroup") as? String)

    subscript<Value>(setting: Setting<Value>) -> Value { object(forKey: setting.key) as? Value ?? setting.usual }
}
