<picture>
  <source media="(prefers-color-scheme: dark)" srcset="brand/logo-dark.svg">
  <img src="brand/logo.svg" alt="Plainkey" width="260">
</picture>

Just a keyboard for iPhone and iPad. It never asks for Full Access, so iOS keeps
it off the network: what you type stays on your device.

[App Store](https://apps.apple.com/app/id6853874578) ·
[Website](https://filipecabaco.github.io/plainkey/) ·
[Help](https://filipecabaco.github.io/plainkey/support.html) ·
[Privacy policy](https://filipecabaco.github.io/plainkey/privacy.html)

<img src="brand/screenshots.png" alt="Three screens: typing a message, searching emoji, and the code keys in dark mode" width="720">

## Features

- Looks and works like Apple's keyboard
- Type in up to three of 22 languages at once, with nothing to switch
- Autocorrect, suggestions and swipe typing that learn from you, on the device only
- Emoji search in your languages
- Optional keys for numbers, math and code, off until you turn them on

## Build

You need Xcode 26 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
xcodegen generate
open Plainkey.xcodeproj
```

Run it, then add the keyboard in Settings → General → Keyboard → Keyboards →
Add New Keyboard → Plainkey, and switch to it with the globe key.

[CONTRIBUTING.md](CONTRIBUTING.md) covers running on a device, how the code is
organized and how to change it.

## License

The code is under the [MIT license](LICENSE). The word lists are under CC BY-SA 4.0,
with [credits](words/README.md). The website's font, Figtree, is under the
[SIL Open Font License](site/fonts/OFL.txt).
