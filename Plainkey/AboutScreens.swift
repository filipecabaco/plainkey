import SwiftUI

/// What iOS enforces, rather than what the app promises.
struct PrivacyScreen: View {
    /// When the keyboard was last asked to forget; it obeys when it next opens.
    @AppStorage(.forgetWordsAt) private var forgetWordsAt: Double
    @State private var asksToForget = false

    var body: some View {
        Form {
            Section {
                fact("It can’t go online", "Plainkey never asks for Full Access, so iOS keeps the keyboard off the network.", "wifi.slash")
                fact("Nothing is collected", "There are no accounts, ads or statistics.", "tray")
                fact("Passwords use Apple’s keyboard", "iOS switches to its own in password fields.", "key")
            } footer: {
                Text("iOS warns that a keyboard can access what you type. Every keyboard can, or it couldn’t correct your words. This one has no way to send them.")
            }
            Section {
                Button("Forget learned words", role: .destructive) { asksToForget = true }
                    .confirmationDialog("Forget learned words?", isPresented: $asksToForget, titleVisibility: .visible) {
                        Button("Forget", role: .destructive) { forgetWordsAt = Date().timeIntervalSince1970 }
                    } message: {
                        Text("The keyboard will forget your new words, and which words you use most and together.")
                    }
            } header: {
                Text("Learned words")
            } footer: {
                Text("The keyboard learns new words you type three times or keep after a correction. It counts the words you use, and which ones follow each other, to suggest them first. All of it stays on this \(UIDevice.current.model).")
            }
            Section { Link("Privacy policy", destination: URL(string: "https://filipecabaco.github.io/plainkey/privacy.html")!) }
        }
        .navigationTitle("Privacy")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func fact(_ title: String, _ text: String, _ symbol: String) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: symbol).foregroundStyle(.tint)
        }
        .padding(.vertical, 2)
    }
}

/// The word lists' licences require these credits.
struct AboutScreen: View {
    private let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""

    var body: some View {
        Form {
            Section {
                LabeledContent("Version", value: version)
                LabeledContent("License", value: "MIT")
            } footer: {
                Text("Plainkey is free and open source.")
            }
            Section {
                credit("wordfreq", "Robyn Speer, CC BY-SA 4.0. Includes data from Google Books Ngrams, the Leeds Internet Corpus, Wikipedia, ParaCrawl, OpenSubtitles and SUBTLEX.", "https://github.com/rspeer/wordfreq")
                credit("FrequencyWords", "Hermit Dave, from OpenSubtitles 2018, CC BY-SA 4.0", "https://github.com/hermitdave/FrequencyWords")
                credit("Tatoeba", "Sentences, CC BY 2.0 FR", "https://tatoeba.org")
                credit("Unicode CLDR", "Emoji names, Unicode License v3", "https://cldr.unicode.org")
            } header: {
                Text("Word lists")
            } footer: {
                Text("The lists were filtered and combined for Plainkey, and are shared under CC BY-SA 4.0.")
            }
            #if DEBUG
            Section { NavigationLink("Try other fields") { FieldsScreen() } }
            #endif
        }
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func credit(_ name: String, _ text: String, _ address: String) -> some View {
        Link(destination: URL(string: address)!) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(Color.secondary)
            }
        }
    }
}
