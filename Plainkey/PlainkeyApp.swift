import SwiftUI

/// The keyboard's settings, and a field to try it in.
@main
struct PlainkeyApp: App {
    var body: some Scene {
        WindowGroup {
            NavigationStack { HomeScreen() }
        }
    }
}

extension AppStorage {
    init(_ setting: Setting<Value>) where Value == Bool { self.init(wrappedValue: setting.usual, setting.key, store: .shared) }
    init(_ setting: Setting<Value>) where Value == Int { self.init(wrappedValue: setting.usual, setting.key, store: .shared) }
    init(_ setting: Setting<Value>) where Value == Double { self.init(wrappedValue: setting.usual, setting.key, store: .shared) }
}

private struct HomeScreen: View {
    @AppStorage(.numberKeys) private var numberKeys: Bool
    @AppStorage(.mathKeys) private var mathKeys: Bool
    @AppStorage(.codeKeys) private var codeKeys: Bool
    @AppStorage(.numberRow) private var numberRow: Bool
    @AppStorage(.punctuationKeys) private var punctuationKeys: Bool
    @AppStorage(.atKey) private var atKey: Bool
    @AppStorage(.autoCapitalization) private var autoCapitalization: Bool
    @AppStorage(.showsDictation) private var showsDictation: Bool
    @AppStorage(.swipeMovesCursor) private var swipeMovesCursor: Bool
    @AppStorage(.startsWithEmoji) private var startsWithEmoji: Bool
    @AppStorage(.emoticons) private var emoticons: Bool
    @AppStorage(.mostUsedEmoji) private var mostUsedEmoji: Int
    @State private var text = ""
    @State private var languages: [Language] = []
    @State private var isAdded = Self.keyboardIsAdded
    @FocusState private var isTyping: Bool
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Form {
            if isAdded { tryIt } else { SetupSection() }
            typing
            emoji
            Section {
                NavigationLink { ExtraKeysScreen() } label: {
                    LabeledContent("Extra keys", value: extraKeys.isEmpty ? "Off" : extraKeys.formatted(.list(type: .and, width: .narrow)))
                }
                NavigationLink("Privacy") { PrivacyScreen() }
                NavigationLink("About") { AboutScreen() }
            }
        }
        .navigationTitle("Plainkey")
        .scrollDismissesKeyboard(.interactively)
        // The keyboard reads its settings when it opens.
        .onChange(of: [numberRow, punctuationKeys, atKey, emoticons, autoCapitalization, showsDictation, startsWithEmoji, swipeMovesCursor]) { isTyping = false }
        .onChange(of: scenePhase) { if scenePhase == .active { isAdded = Self.keyboardIsAdded } }
    }

    private var extraKeys: [String] {
        (numberKeys ? ["Numbers"] : []) + (mathKeys ? ["Math"] : []) + (codeKeys ? ["Code"] : [])
    }

    private var tryIt: some View {
        Section {
            TextField("Type here to try it", text: $text, axis: .vertical)
                .focused($isTyping)
        } footer: {
            Text("Hold \(Image(systemName: "globe")) on the keyboard and choose Plainkey.")
        }
    }

    private var typing: some View {
        Section("Typing") {
            NavigationLink { LanguagesScreen() } label: {
                LabeledContent("Languages") { Text(languages.map(\.name).formatted(.list(type: .and, width: .narrow))) }
            }
            .onAppear { languages = Language.chosen(in: .shared) }
            Picker("Swiping on letters", selection: $swipeMovesCursor) {
                Text("Types words").tag(false)
                Text("Moves cursor").tag(true)
            }
            Toggle("Auto-Capitalization", isOn: $autoCapitalization)
            Toggle("Number row", isOn: $numberRow)
            Toggle("Comma and period keys", isOn: $punctuationKeys)
            Toggle("@ key", isOn: $atKey)
            Toggle("Dictation microphone", isOn: $showsDictation)
        }
    }

    private var emoji: some View {
        Section {
            Stepper(value: $mostUsedEmoji, in: 0...50, step: 5) {
                LabeledContent("Most used", value: mostUsedEmoji == 0 ? "Off" : "\(mostUsedEmoji)")
            }
            Toggle("Suggest emoji for :)", isOn: $emoticons)
            Toggle("Start with emoji", isOn: $startsWithEmoji)
        } header: {
            Text("Emoji")
        } footer: {
            Text("Typing :) or <3 offers emoji above the keys. With Start with emoji, empty messages open on the emoji, for quick replies, and ABC shows the letters.")
        }
    }

    private static var keyboardIsAdded: Bool {
        guard let id = Bundle.main.bundleIdentifier else { return false }
        return KeyLayout.keyboards.contains { $0.hasPrefix(id + ".") }
    }
}

/// Shown until the keyboard is on.
private struct SetupSection: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        Section {
            VStack(spacing: 12) {
                Image(.mark)
                    .accessibilityHidden(true)
                Text("Turn on Plainkey")
                    .font(.title2.bold())
                Text("In Settings, tap Keyboards and turn on Plainkey. Then come back here to try it.")
                    .foregroundStyle(.secondary)
                Button {
                    openURL(URL(string: UIApplication.openSettingsURLString)!)
                } label: {
                    Text("Open Settings").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.top, 8)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
        }
    }
}
