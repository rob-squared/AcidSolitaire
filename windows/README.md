# AcidSolitaire Collection — Windows (.NET 8 WPF)

Build and run from this folder:

    dotnet run -c Release

or make a standalone build:

    dotnet publish -c Release -r win-x64 --self-contained false

Needs the .NET 8 SDK (or newer) on Windows. The app uses no NuGet packages.

## Installer (MSI)

    dotnet build Installer -c Release -p:Platform=x64

Use `arm64` for ARM PCs. The `.msi` lands under `Installer\bin\`. It installs to Program Files with a Start menu
shortcut, includes .NET, and replaces an older installed version. The WiX tools it needs download by themselves.

## Microsoft Store package (MSIX)

`Packaging/` holds everything for the Store: the package manifest, the tile and taskbar images, and a script
that builds the package. Microsoft signs and hosts MSIX packages for free, so no certificate is needed.

1. Install the **Windows SDK** once (it comes with Visual Studio, or get it on its own from
   https://developer.microsoft.com/windows/downloads/windows-sdk/). The script uses its makeappx and makepri tools.
2. In Partner Center, reserve the app name, then open **Product management › Product identity** and copy
   `Package/Identity/Name`, `Package/Identity/Publisher` and `Package/Properties/PublisherDisplayName`
   into `Packaging/store.json`. `displayName` there must be the name you reserved.
3. From this folder, in PowerShell:

       .\Packaging\build-msix.ps1

   This builds x64 and Arm64 versions (self-contained, so players don't need .NET) and bundles them into
   `bin\msix\AcidSolitaire_<version>.msixbundle`. Upload that file in the **Packages** step of your submission.
   If PowerShell refuses to run the script, run it with `powershell -ExecutionPolicy Bypass -File .\Packaging\build-msix.ps1`.
4. For each update, raise `<Version>` in `AcidSolitaire.csproj` (1.2.0 → 1.2.1 …). The package version is
   that number with `.0` on the end, as the Store requires.

To try the package on your own PC before uploading, run `.\Packaging\build-msix.ps1 -Architectures x64 -Sign`.
It signs the package with a test certificate and prints the two commands to trust it and install it.

`Packaging/StoreListingLogo-300x300.png` is the square logo Partner Center asks for on the Store listing page.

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
