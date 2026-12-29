# Contributing

Bug reports and small fixes are welcome. For a new feature, open an issue first:
Plainkey stays close to Apple's keyboard, and most ideas are better left out.

Two rules don't bend:

- No Full Access, no network code, nothing collected.
- Anything beyond a plain keyboard is off until the user turns it on.

## Reporting a bug

Say which iPhone or iPad and iOS version, which languages are on, which app you
were typing in, and what you typed. Leave out anything private.

## Changing the code

You need Xcode 26 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen)
(`brew install xcodegen`). There are no other dependencies.

1. `xcodegen generate`, then open `Plainkey.xcodeproj`. Run it again after
   adding, moving or removing a file. The project file isn't in git; `project.yml` is.
2. Run the Plainkey scheme and turn the keyboard on, as the README describes.
3. Run the tests with ⌘U or `scripts/test.sh`. Pull requests run them too.
4. Try the change with the keyboard open in a real app, on a device if you can.

### On a device

Code signing is off by default. Create `Config/Secrets.xcconfig` (ignored by git)
with your own values:

```
CODE_SIGNING_ALLOWED = YES
DEVELOPMENT_TEAM = your-team-id
APP_BUNDLE_ID = your.own.identifier
```

## Where things are

| Folder | What is in it |
|---|---|
| `Plainkey/` | The app: turning the keyboard on, and its settings |
| `Shared/` | Built into both: settings, languages and layouts, the extra keys |
| `KeyboardExtension/Keyboard/` | `KeyboardViewController`, one file for each job |
| `KeyboardExtension/Words/` | Suggestions, corrections, swipes and learning. No views, so it is what the tests cover |
| `KeyboardExtension/Views/` | Keys, colors and sizes, the accent picker, the swipe gesture |
| `KeyboardExtension/Emoji/` | The emoji, their search and their grid |
| `KeyboardExtension/Resources/` | Word lists and emoji, all made by `scripts/` |
| `words/` | The word lists' sources, [how to rebuild them](words/README.md) and their credits |
| `Tests/` | Tests of `Words/`, `Shared/` and the emoji search |
| `site/` | The website, published when it changes on `main` |

### From a tap to a word

1. `KeyArea` finds the key nearest to the finger, and `TouchModel` decides
   between neighbors.
2. `KeyTouches.swift` tells taps, holds and slides apart and calls `press`.
3. `Typing.swift` does what the key says. Text goes through `edit`, which also
   schedules `syncWithText`, as apps take a moment to report the change.
4. A space or punctuation calls `endWord` in `Suggestions.swift`, which asks
   `Multilingual` for a correction and counts the word in `Habits`.
5. `refreshBar` shows the new suggestions.

### Good to know

- Keys change in place while typing. `rebuild` replaces them, which would cancel
  other fingers' touches, so it is only for changing pages or fields.
- Everything on the way from a tap to a letter runs on the main thread. Keep it
  well under a millisecond, and leave the rest for `syncWithText`.
- iOS ends keyboards that use too much memory. Word lists are read straight from
  their files; don't load them into arrays or dictionaries.
- The keyboard can read the app's settings but not write to them, so what it
  learns stays in its own storage.
- Password and phone fields always get the system keyboard, and apps can refuse
  other keyboards or misreport what a field is for.
- iOS doesn't say which language is in use, and doesn't share Apple's predictions.
  Both are worked out from the words before the cursor.

## Common changes

**A setting:** add it to `Shared/Settings.swift`, a control for it in
`Plainkey/PlainkeyApp.swift`, and read it in `fieldChanged` in
`KeyboardViewController.swift`.

**A code language:** add a case to `Shared/CodeLanguage.swift` with its keywords.

**Other extra keys:** math signs and code symbols are lists in
`Shared/ExtraTab.swift`. A new set is a case there, a setting, and a switch in
`Plainkey/ExtraKeysScreen.swift`.

**A language:** describe it in `scripts/build_wordlists.exs`, add it to `listed`
and `accents` in `Shared/Language.swift`, and run the scripts as
[`words/README.md`](words/README.md) says. `scripts/build_emoji.exs` adds its emoji names. The tests check
that nothing is missing. Only languages that fit the Latin keys work for now.
