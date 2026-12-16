# AcidSolitaire Collection — Android (Kotlin + Jetpack Compose)

Open this folder in Android Studio (Ladybug 2024.2 or newer) and let Gradle sync,
then Run on a phone or emulator (Android 10+).

- Gradle 9.6.0, Android Gradle Plugin 9.5.3 (matching Android Studio, so it doesn't prompt to upgrade), Kotlin 2.0.21, Compose BOM 2024.12.01
- compileSdk/targetSdk 35, minSdk 29
- applicationId `com.robsquared.acidsolitaire` — change it in `app/build.gradle.kts`
  if you already publish the Android app under a different ID.

## Matched to a recording of the original
- **Sounds** – card touch/lift/land use the short tick, dealing from the stock the low plink, cards going home the echoing plink; a new deal plays only the start riff. Undo, redo and the menu are silent, as in the original.
- **Toolbar** – green circular arrow = Restart Current Game, orange arrow = Redo Move, red arrow = Undo Move. Pressed buttons swell and a small copy floats up with the button's name.
- **"Are you sure?"** – New Game and Restart ask first while a game is underway and hasn't been lost.
- **Launch screen** – the AcidSolitaire logo and the AcidSolitaire Collection badge, then straight into your last game.
- **Title** – the game's name drops into the top-right corner letter by letter.
- **Win screen** – starfield over a blue floor; the stats slide toward you from the horizon. Drag up or down to scrub them back and forth (flick to fling). A random fact (one of 500: biology, chemistry, physics, engineering, history, art) ticks across the top a phrase at a time.
- **Status Bar** – Settings › General › Display shows or hides the status bar.

## Layout
- `model/` – cards, seeded deals (same game numbers as iPhone), rules, hints, useful-move count
- `game/GameController.kt` – moves, undo/redo, auto-move, stats, saving, backup
- `data/` – settings, stats, SoundPool sounds with global volume, wallpapers
  (photo picker + MediaStore albums), XML backup in the same format as the iPhone app
- `ui/` – menu, board (drag/tap with animation), toolbar, banners, win crawl and fireworks,
  settings screens, card finder
- `res/drawable-nodpi`, `res/raw` – the original art and sounds (sounds converted to OGG)
