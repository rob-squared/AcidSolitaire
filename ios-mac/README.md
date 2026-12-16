# AcidSolitaire Collection (SwiftUI rebuild)

Open `AcidSolitaire.xcodeproj` in Xcode 16 or newer. Select your Team under
Signing & Capabilities, then build to an iPhone or simulator (iOS 17+).

The bundle ID is `com.robsquared.acidsolitaire` (iPhone, iPad and Mac), set under the target's
Signing & Capabilities. It's a new app ID, not the original Red Mercury listing.

## Layout
- `Models/` – cards, seeded deals by game number, rules for Solitaire, Freecell and Spider
- `Engine/GameController.swift` – moves, undo/redo, auto-move, hints, stats, saving
- `Services/` – settings, sounds (global volume), stats, wallpapers (PhotoKit albums), XML backup
- `Views/` – menu, board, toolbar, win screen, settings screens
- `Assets.xcassets` / `Sounds/` – original art and sounds unpacked from the 7.0.0 .ipa

## Matched to a recording of the original
- **Sounds** – card touch/lift/land use the short tick, dealing from the stock the low plink, cards going home the echoing plink; a new deal plays only the start riff. Undo, redo and the menu are silent, as in the original.
- **Toolbar** – green circular arrow = Restart Current Game, orange arrow = Redo Move, red arrow = Undo Move. Pressed buttons swell and a small copy floats up with the button's name.
- **"Are you sure?"** – New Game and Restart ask first while a game is underway and hasn't been lost.
- **Launch screen** – the AcidSolitaire logo and the AcidSolitaire Collection badge, then straight into your last game.
- **Title** – the game's name drops into the top-right corner letter by letter.
- **Win screen** – starfield over a blue floor; the stats slide toward you from the horizon. Drag up or down to scrub them back and forth (flick to fling). A random fact (one of 500: biology, chemistry, physics, engineering, history, art) ticks across the top a phrase at a time.
- **Status Bar** – Settings › General › Display shows or hides the time/battery bar (iPhone/iPad).

## New in this version
- **Album backgrounds** – Settings › Select Background Image › Choose an Album…
- **Random background on win** – toggle on the same screen (album photo, or another built-in)
- **XML backup/restore** – Settings › Backup & Restore (settings, stats, unfinished list, games in progress)
- **Drag cards off the foundations** – a card dragged off stays put; auto-move skips it until you put it back
- **Global volume slider** – Settings › Game Sound (drag to zero or tap the speaker to mute)

## Mac version (Mac Catalyst — native on Apple Silicon and Intel)
The same target builds a real Mac app. In Xcode, pick **My Mac** as the run destination and press Run.
Release builds are Universal (arm64 + x86_64) and need macOS 14 Sonoma or later.

Mac keyboard shortcuts: ⌘Z undo, ⇧⌘Z redo, ⌘R restart this deal, ⌘N new game, H hint,
⌘F card finder, ⌘, settings, Esc back to the game collection.

### Sharing it so it opens on any Mac
A Mac app downloaded from the internet must be signed with a **Developer ID** certificate and
**notarized** by Apple, or Gatekeeper blocks it. This needs a paid Apple Developer Program membership.

Easiest (in Xcode):
1. Signing & Capabilities → choose your Team.
2. Run destination **Any Mac**, then Product → Archive.
3. In the Organizer: Distribute App → **Direct Distribution** → Distribute.
   Xcode signs with your Developer ID, uploads to Apple's notary service and waits.
4. When it says the app is notarized, click Export, then zip the app (right-click → Compress) and share the zip.

From Terminal (repeatable):
1. Create an app-specific password at account.apple.com (Sign-In and Security → App-Specific Passwords).
2. Once: `xcrun notarytool store-credentials AcidSolitaireNotary --apple-id you@example.com --team-id ABCDE12345 --password <that password>`
3. Each release: `TEAM_ID=ABCDE12345 ./mac/build-mac.sh` → `build/mac/AcidSolitaire-mac.zip`

The script archives, exports with Developer ID, notarizes, staples the ticket and checks it with Gatekeeper.
