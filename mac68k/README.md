# AcidSolitaire for 68k Macintosh

The AcidSolitaire Collection (AcidSolitaire, AcidFreecell and AcidSpider) for classic 68k Macs, made for
**Mac OS 8.1**. It also runs on System 7.1 and later. Built with [Retro68](https://github.com/autc04/Retro68).

## What you need

- A 68020, 68030 or 68040 Mac with colour (32-bit Color QuickDraw). Mac OS 8.1 itself needs a 68040.
- A screen of 640×480 or larger, set to 256 colours or more. The window is 632×436, so it fits a 640×480 screen.
- 4 MB of memory for the app (3 MB minimum; change it in the Finder's Get Info window).

## Installing

- **Emulators (Basilisk II, Mini vMac II, etc.):** mount `AcidSolitaire.dsk` and copy the app to your hard disk.
- **A real Mac:** copy `AcidSolitaire.bin` across, then open it with StuffIt Expander (it's MacBinary). You can also
  write the `.dsk` image to a disk or card.

Settings, statistics and each game in progress are saved in *AcidSolitaire Prefs* in the Preferences folder.

## What's included

- All three games: Klondike (draw 1 or 3), Freecell, and Spider (1, 2 or 4 suits). They use the same engine and
  the same numbered deals as the other versions, so game #N gives the same cards everywhere.
- Click a card to send it to the best place, or drag it (or a run of cards) wherever you like.
- Undo and redo, hints, Find Card, and automatic moves to the top stacks. Solitaire finishes itself once every
  card is face up, turning over the deck as it goes.
- "One Useful Move Left" / "No Moves Left" warnings, New Game, Restart Game and Play Game Number (with a
  confirmation before abandoning a game).
- Full statistics. The win screen shows your stats and a random fact from the same list of 500.
- The original sounds, card art and empty-pile markers.
- The 5 card backs, the 5 backgrounds (optionally a new one after each win) and simple card faces.
- Card animation, which can be turned off for slower Macs.
- A How to Play window.
- File › Export Backup and Import Backup, in the same XML format as the other versions. A backup moves
  settings, stats and games in progress between this version and the iPhone, Android, Windows, Linux and web
  versions. Exported files are SimpleText documents. Import accepts a file of any type, so a backup copied
  from a PC works too.

Not in this version: the volume slider (Sound is on or off, and the Mac's own volume setting applies), photo and
album backgrounds (a backup that uses one keeps this version's current background), and the phone-only features
(haptics, VoiceOver/TalkBack labels).

## Building

1. Build Retro68 for 68k: `build-toolchain.bash --no-ppc --no-carbon`.
2. From this folder:
   ```
   mkdir build && cd build
   cmake .. -DCMAKE_TOOLCHAIN_FILE=<Retro68-build>/toolchain/m68k-apple-macos/cmake/retro68.toolchain.cmake
   make
   python3 ../tools/package.py AcidSolitaire.bin ../dist
   ```
   `package.py` sets the Finder's "has bundle" flag (so the app shows its icon) and makes an 8 MB HFS disk image.
   Making the image needs hfsutils.

The pictures, sounds, facts and help text are already converted in `res/` and `Assets.r.in`. If the shared art
(`web/img`), sounds (`web/snd`), `facts.json` or `help.json` change, run `python3 tools/make_assets.py` again.
It needs Pillow and ffmpeg.

## How it's put together

| File | What it does |
| --- | --- |
| `src/engine.c` | The game rules: a C port of `web/js/engine.js`, function by function. |
| `src/layout.c` | Card and pile positions, with the same proportions as `web/js/view.js`. |
| `src/game.c` | The controller: clicks, drags, auto-moves, undo/redo, hints, stats, win and no-moves screens. Follows `web/js/game.js`. |
| `src/gfx.c` | Drawing. Everything is drawn in 256 colours into offscreen buffers, using its own masked blitter, then copied to the window in one CopyBits. That keeps it fast and flicker-free on 68k Macs. |
| `src/main.c`, `src/help.c` | Menus, the event loop, dialogs, Apple events and the How to Play window. |
| `src/machdr.h` | The Mac headers and the few helpers that differ between this classic build and the Carbon build in `../macosx-ppc` (Mac OS X 10.4/10.5), which compiles the same files. |
| `src/sound.c`, `src/prefs.c` | Sound Manager playback (3 channels) and the prefs file. |
| `src/backup.c` | XML backup and restore (see `web/js/backup.js`), with its own small XML reader, JSON reader/writer and base64. |
| `AcidSolitaire.r` | Menus, dialogs, alerts, version, Finder bundle and memory size. |
| `tools/make_osx_rsrc.sh` | Rebuilds `../macosx-ppc/Resources/AcidSolitaire.rsrc` from the same resources. |
| `tools/make_assets.py` | Converts the shared art to the Mac's standard 256-colour palette, converts the sounds to `'snd '` resources, and writes `Assets.r.in`. |

## Testing

- `test/engine_test.c` and `test/engine_test.js` play the same games with the C and JavaScript engines and print
  every step. The two outputs must match exactly:
  `gcc -o engine_test test/engine_test.c src/engine.c && ./engine_test 0 123456 1 1 > c.txt && node test/engine_test.js 0 123456 1 1 > j.txt && cmp c.txt j.txt`
- `test/playscript.c` turns a winning game into the mouse drags and clicks that play it, for driving the real app
  in an emulator.
- The app was tested in Executor 2000 (it needs no Apple ROM) at 640×480 in 256 colours and at 800×600 in millions
  of colours: all three games, a complete won game, menus, dialogs, stats, help, saving, and backups both ways
  (an exported backup checked with the web engine, and a backup in the other versions' format imported). It hasn't been run on
  real 68k hardware or under Apple's own Mac OS 8.1 yet.
