# AcidSolitaire for Mac OS X 10.4 / 10.5 (PowerPC and Intel)

An Xcode 3 project for PowerPC Macs (G3, G4, G5) running Tiger or Leopard. It builds a Universal app that
also runs on Intel Macs with 10.4 or 10.5. It's the 68k classic version's C code (`../mac68k/src`) built
for Carbon. Both old-Mac versions share one codebase, and the game engine is the same port of `engine.js`, so
game numbers deal the same cards as every other version.

## Building

1. On Leopard, install Xcode 3.1.4 and keep **Mac OS X 10.4 Support** selected in the installer. That option
   installs the 10.4u SDK this project uses.
2. Get the whole repository. The project uses the shared code in `mac68k/src`, so the `macosx-ppc` folder
   alone isn't enough.
3. Open `macosx-ppc/AcidSolitaire.xcodeproj`, choose the **Release** configuration, and click **Build**.
   The app is at `macosx-ppc/build/Release/AcidSolitaire.app`.

If Xcode says the SDK is missing (the 10.4 Support option wasn't installed), open the target's build
settings and change **Base SDK** to Mac OS X 10.5 and **Mac OS X Deployment Target** to 10.5. The app then
needs Leopard.

## What's in the app

Everything in the 68k version:

- All three games, with click and drag, card animation, auto-moves and auto-finish.
- Undo and redo, hints, Find Card, and Play Game Number.
- Full statistics and the win screen with facts.
- The 5 card backs, the 5 backgrounds and simple card faces.
- The original sounds and How to Play.
- XML backups that move to and from the other versions.

A few things follow Mac OS X conventions:

- Quit and About are in the application menu.
- Hint is **Shift-Command-H**, because Command-H is Hide on Mac OS X.
- Settings and saved games are in `~/Library/Preferences/AcidSolitaire Prefs`.
- Backups use the standard Mac OS X save and open sheets.

## Files

| File | What it is |
| --- | --- |
| `AcidSolitaire.xcodeproj` | The Xcode 3 project (Carbon application, `ppc i386`, 10.4u SDK). |
| `Info.plist` | Bundle info: `com.robsquared.acidsolitaire`, version 1.2, needs 10.4. |
| `Resources/AcidSolitaire.rsrc` | Menus, dialogs, card art, backgrounds, sounds, facts and help as one resource file. Carbon opens it automatically because it has the same name as the app. |
| `Resources/AcidSolitaire.icns` | The app icon, in the formats 10.4 and 10.5 read. |
| `tools/make_icns.py` | Rebuilds the icon from the iPhone/Mac app icon. |

`AcidSolitaire.rsrc` is built from `mac68k/AcidSolitaire.r` and the converted assets. After changing those,
run `mac68k/tools/make_osx_rsrc.sh`, which needs the Retro68 Rez tool.

## Testing

This was built and checked without a PowerPC Mac. The code compiled cleanly against Retro68's Carbon
interfaces, and the shared code was run and played in a classic Mac emulator. Apple's own 10.4u SDK and a
real Tiger/Leopard machine haven't been tried yet. If Xcode reports an error, send me the message and I'll fix
it.
