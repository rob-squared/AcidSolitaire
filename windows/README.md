# AcidSolitaire Collection — Windows (.NET 8 WPF)

Build and run from this folder:

    dotnet run -c Release

or make a standalone build:

    dotnet publish -c Release -r win-x64 --self-contained false

Needs the .NET 8 SDK (or newer) on Windows. No NuGet packages are used.

## Matched to a recording of the original
- **Sounds** – card touch/lift/land use the short tick, dealing from the stock the low plink, cards going home the echoing plink; a new deal plays only the start riff. Undo, redo and the menu are silent, as in the original.
- **Toolbar** – green circular arrow = Restart Current Game, orange arrow = Redo Move, red arrow = Undo Move. Pressed buttons swell and a small copy floats up with the button's name.
- **"Are you sure?"** – New Game and Restart ask first while a game is underway and hasn't been lost.
- **Launch screen** – the AcidSolitaire logo and the AcidSolitaire Collection badge, then straight into your last game.
- **Title** – the game's name drops into the top-right corner letter by letter.
- **Win screen** – starfield over a blue floor; the stats slide toward you from the horizon. Drag up or down to scrub them back and forth (flick to fling). A random fact (one of 500: biology, chemistry, physics, engineering, history, art) ticks across the top a phrase at a time.

## Layout
- `Model/` – cards, seeded deals (same game numbers as iPhone and Android), rules, hints, useful-move count
- `Game/GameController.cs` – moves, undo/redo, auto-move, stats, saving, backup
- `Data/` – settings, stats, sounds with global volume, wallpapers (picture or folder), XML backup
- `UI/` – menu, board (drag, click, animation, banners, win crawl), toolbar, Settings/Stats/Card Finder windows
- `Assets/` – the original art and sounds

Your settings, stats and games are saved in `%LOCALAPPDATA%\AcidSolitaire`.

Keyboard: Ctrl+Z undo, Ctrl+Y redo, F2 new game, H hint, Esc back to the game collection.
