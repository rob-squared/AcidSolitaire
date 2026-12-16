# AcidSolitaire Collection — Web version

Plain HTML, CSS and JavaScript with the original art and sounds. No build step and no server code.

## Matched to a recording of the original
- **Sounds** – card touch/lift/land use the short tick, dealing from the stock the low plink, cards going home the echoing plink; a new deal plays only the start riff. Undo, redo and the menu are silent, as in the original.
- **Toolbar** – green circular arrow = Restart Current Game, orange arrow = Redo Move, red arrow = Undo Move. Pressed buttons swell and a small copy floats up with the button's name.
- **"Are you sure?"** – New Game and Restart ask first while a game is underway and hasn't been lost.
- **Launch screen** – the AcidSolitaire logo and the AcidSolitaire Collection badge, then straight into your last game.
- **Title** – the game's name drops into the top-right corner letter by letter.
- **Win screen** – starfield over a blue floor; the stats slide toward you from the horizon. Drag up or down to scrub them back and forth (flick to fling). A random fact (one of 500: biology, chemistry, physics, engineering, history, art) ticks across the top a phrase at a time.

## Put it online
Upload **everything in this folder** (keep the folder structure) to any web host:
GitHub Pages, Netlify, Cloudflare Pages, or your own server. It can live at the site root
or in a sub-folder like `example.com/solitaire/`.

Use **https** if you can: that's what lets browsers install it as an app and play offline.

## Try it on your computer first
Double-clicking `index.html` works. For the full experience (offline mode, "Install"),
serve the folder instead, for example:

    python3 -m http.server 8000

then open http://localhost:8000

## Installing like an app
- iPhone / iPad (Safari): Share → **Add to Home Screen**
- Android (Chrome): menu → **Install app** / **Add to Home screen**
- Windows / Mac (Chrome or Edge): install icon in the address bar
- Mac (Safari): File → **Add to Dock**

It opens full screen with its own icon and works offline after the first visit.

## Updating
After changing any file, edit the `VERSION` line at the top of `sw.js`
(for example `acidsolitaire-web-1.0.1`) so returning visitors get the new files.

## Where things are saved
In each visitor's own browser (localStorage and IndexedDB): settings, stats, games in progress,
and chosen background pictures. Nothing is sent anywhere. Settings → Backup & Restore exports an
XML file that also restores on the iPhone, Mac, Android and Windows versions.

## Files
- `index.html`, `style.css` — the page
- `js/engine.js` — rules and the shuffle (same game numbers as the other versions)
- `js/game.js` — moves, undo/redo, auto-move, hints, stats
- `js/view.js` — drawing the board, menu, banners and win screen; touch and mouse
- `js/ui.js` — toolbar, Settings, Card Finder, keyboard shortcuts
- `js/store.js`, `js/sound.js`, `js/wallpaper.js`, `js/backup.js`
- `img/`, `snd/`, `icons/` — the original art, sounds and app icons
- `manifest.webmanifest`, `sw.js` — install and offline support
