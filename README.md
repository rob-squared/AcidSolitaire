# AcidSolitaire Collection

Solitaire, Freecell and Spider — the 2009 AcidSolitaire Collection rebuilt for current devices.
Version 1.0 · App ID `com.robsquared.acidsolitaire` (iPhone, iPad, Mac, Android) · Copyright (C) 2026 robsquared ·
[Privacy Policy](https://sites.google.com/rob-squared.com/acidsolitaire/home)

| Folder | Platform | How to build |
| --- | --- | --- |
| `ios-mac/` | iPhone, iPad and Mac (SwiftUI, Mac Catalyst) | Open `ios-mac/AcidSolitaire.xcodeproj` in Xcode 16+ |
| `android/` | Android (Kotlin, Jetpack Compose) | Open the `android` folder in Android Studio |
| `windows/` | Windows (.NET 8, WPF) | In `windows/`: `dotnet publish -c Release -r win-x64 --self-contained false`. Microsoft Store package: `.\Packaging\build-msix.ps1` (see `windows/README.md`) |
| `linux/` | Ubuntu / Xubuntu (Python + WebKitGTK) | In `linux/`: `./build-deb.sh`, then `sudo apt install ./acidsolitaire_1.0.0_all.deb` |
| `web/` | Browser / installable web app | Upload the contents of `web/` to any static host |

Each folder has its own README with details.

## Shared across platforms

- **Game rules** live in the same model on every platform: `Board.swift`, `Board.kt`, `Board.cs` and `engine.js`. Fix a rule in all four.
- **Deals** are deterministic: game #N is the same deal everywhere.
- **Backups** use one XML format, so a backup from any version restores on any other.
- **`facts.json`** is the master list of the 500 win-screen facts. Copies live in `ios-mac/AcidSolitaire/Resources/`, `android/app/src/main/res/raw/`, `windows/Assets/` and (as `facts.js`) `web/js/`.
- **`linux/app/`** is a copy of the web version (with Ogg sounds and no offline cache). After changing `web/js`, copy it to `linux/app/js` too.

## Notes

- Search the code for `AUTO-FINISH WITH DECK` to find (or undo) the Solitaire auto-finish that also turns over the deck.
- Android signing keys (`*.jks`, `*.keystore`) and `local.properties` are ignored by git.
