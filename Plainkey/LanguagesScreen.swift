import SwiftUI

/// Which languages the keyboard suggests, corrects and swipes in.
struct LanguagesScreen: View {
    @State private var chosen = Language.chosen(in: .shared)
    @State private var layout = KeyLayout.chosen(in: .shared, for: Language.chosen(in: .shared))
    private let onPhone = Language.onPhone
    private let others = Language.all.filter { !Language.onPhone.contains($0) }

    var body: some View {
        Form {
            Section {
                ForEach(onPhone, content: toggle)
            } header: {
                Text("On this \(UIDevice.current.model)")
            } footer: {
                Text("Choose up to \(Language.limit). The keyboard follows the one you’re writing in, so there’s nothing to switch.")
            }
            Section("More languages") {
                ForEach(others.filter(\.isListed), content: toggle)
            }
            Section {
                ForEach(others.filter { !$0.isListed }, content: toggle)
            } header: {
                Text("Basic")
            } footer: {
                Text("These use only your \(UIDevice.current.model)’s dictionary: they correct words, but have few suggestions and no swipe typing.")
            }
            Section {
                Picker("Layout", selection: $layout) {
                    ForEach(KeyLayout.allCases) { Text($0.name).tag($0) }
                }
            }
        }
        .navigationTitle("Languages")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: layout) {
            // The usual one stays unset, so it follows the languages.
            let isUsual = layout == KeyLayout.usual(for: chosen)
            UserDefaults.shared?.set(isUsual ? nil : layout.rawValue, forKey: KeyLayout.settingKey)
        }
    }

    private func toggle(_ language: Language) -> some View {
        let isOn = chosen.contains(language)
        return Toggle(isOn: Binding(get: { isOn }, set: { set(language, to: $0) })) {
            Text(language.name)
            if !language.isListed && onPhone.contains(language) { Text("Basic") }
        }
        .disabled(isOn ? chosen.count == 1 : chosen.count == Language.limit)
    }

    private func set(_ language: Language, to isOn: Bool) {
        if isOn { chosen.append(language) } else { chosen.removeAll { $0 == language } }
        UserDefaults.shared?.set(chosen.map(\.code), forKey: Language.settingKey)
        layout = KeyLayout.chosen(in: .shared, for: chosen)
    }
}
