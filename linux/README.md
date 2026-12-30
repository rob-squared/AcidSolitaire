# AcidSolitaire Collection for Linux

Solitaire, Freecell and Spider with the original art and sounds, for Ubuntu, Xubuntu and
other Debian/Ubuntu-based desktops (Kubuntu, Lubuntu, Mint, Pop!_OS, Debian 12+).

It's a small native GTK window (Python + WebKitGTK, both part of a standard Ubuntu/Xubuntu
install) around the same game code as the web version, so everything matches the other
platforms: the launch screen, the title that drops in letter by letter, Sparkle Hint, the
"One Useful Move Left" / "No Moves Left" bands, the starfield win screen with its stats
sliding toward you (drag up or down to scrub them) and a random fact across the top.

## Install — option 1: the .deb (recommended)

```
sudo apt install ./acidsolitaire_1.2.0_all.deb
```

`apt` pulls in anything missing. Then open **AcidSolitaire Collection** from the Games
section of the Whisker menu (Xubuntu) or Activities (Ubuntu), or run `acidsolitaire`.

To remove it: `sudo apt remove acidsolitaire`

To rebuild the .deb after changing anything: `./build-deb.sh`

## Install — option 2: just for your user, no package

```
./install.sh
```

Copies the app to `~/.local/share/acidsolitaire-app`, adds a menu entry and icon, and asks
for your password only if WebKitGTK isn't installed yet. `./uninstall.sh` removes it
(`./uninstall.sh --all` also deletes saved games and settings).

You can also run it straight from this folder: `./acidsolitaire`

## Snap Store

`snap/snapcraft.yaml` packages the same app for the Snap Store. It runs in a sandbox, so its saved games and
settings are kept apart from the .deb's, in `~/snap/acidsolitaire/common`. To move them over, use
**Settings → Backup & Restore**. To let it open a folder on a USB drive directly:
`sudo snap connect acidsolitaire:removable-media`

## Requirements

Ubuntu/Xubuntu 22.04 or newer. Packages (already present on a normal desktop install):
`python3-gi gir1.2-gtk-3.0 gir1.2-webkit2-4.1 gstreamer1.0-plugins-base gstreamer1.0-plugins-good`.
On 20.04 it falls back to `gir1.2-webkit2-4.0`.

## Where things are kept

| What | Where |
| --- | --- |
| Saved games, stats, settings, chosen photos | `~/.local/share/acidsolitaire` |
| Window size and position | `~/.config/acidsolitaire/window.json` |

Use **Settings → Backup & Restore** to move everything to or from the iPhone, Android,
Windows, Mac or web versions (same XML format).

## Keys

| Key | Action |
| --- | --- |
| Ctrl+Z / Ctrl+Y (or Ctrl+Shift+Z) | Undo / Redo move |
| N or F2 | New game (asks first if a game is underway) |
| R | Restart current game (asks first) |
| H | Sparkle Hint |
| F | Card Finder |
| Esc | Game collection |
| F11 | Full screen |
| Ctrl+Q | Quit |

## Backgrounds

Settings → Background → **Choose a Folder…** picks every picture in a folder (and its
subfolders, up to 300); turn on *New Random Background on Win* to switch on each win.
**Choose Photos…** picks individual pictures.

Run `./acidsolitaire --debug` to get the WebKit inspector (right-click → Inspect Element)
and JavaScript console messages in the terminal.
