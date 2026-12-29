import SwiftUI

/// All off by default: most people never need them.
struct ExtraKeysScreen: View {
    @AppStorage(.numberKeys) private var numberKeys: Bool
    @AppStorage(.mathKeys) private var mathKeys: Bool
    @AppStorage(.codeKeys) private var codeKeys: Bool
    @State private var languageCount = 0

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $numberKeys) {
                    Text("Numbers")
                    Text("A number pad with + - * / = and %, for spreadsheets and sums")
                }
                Toggle(isOn: $mathKeys) {
                    Text("Math")
                    Text("Signs such as × ≤ √ and π, powers, and Greek letters")
                }
                Toggle(isOn: $codeKeys.animation()) {
                    Text("Code")
                    Text("Symbols, and the keywords of the languages you choose")
                }
            } footer: {
                Text("Adds a button at the top left of the keyboard that switches between these and the letters.")
            }
            if codeKeys {
                Section {
                    NavigationLink { CodeLanguagesScreen() } label: {
                        LabeledContent("Code languages", value: languageCount == 0 ? "None" : "\(languageCount)")
                    }
                } footer: {
                    Text("Each one gets its own keys next to the symbols. With ABC, the bar finds its keywords as you type: “rtn” finds return.")
                }
            }
        }
        .navigationTitle("Extra keys")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            languageCount = CodeLanguage.allCases.filter { UserDefaults.shared?[$0.setting] ?? false }.count
        }
    }
}

private struct CodeLanguagesScreen: View {
    @State private var query = ""

    private var languages: [CodeLanguage] {
        query.isEmpty ? CodeLanguage.allCases : CodeLanguage.allCases.filter {
            Fuzzy.penalty(query, $0.name) != nil || Fuzzy.penalty(query, $0.rawValue) != nil
        }
    }

    var body: some View {
        List(languages) { LanguageToggle(language: $0) }
            .overlay { if languages.isEmpty { ContentUnavailableView.search(text: query) } }
            .searchable(text: $query, prompt: "Find a language")
            .autocorrectionDisabled()
            .navigationTitle("Code languages")
            .navigationBarTitleDisplayMode(.inline)
    }
}

private struct LanguageToggle: View {
    let language: CodeLanguage
    @AppStorage private var isOn: Bool

    init(language: CodeLanguage) {
        self.language = language
        _isOn = AppStorage(language.setting)
    }

    var body: some View { Toggle(language.name, isOn: $isOn) }
}
