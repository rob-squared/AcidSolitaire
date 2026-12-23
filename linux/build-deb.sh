#!/bin/sh
# Builds acidsolitaire_<version>_all.deb for Ubuntu/Xubuntu 22.04 and newer (and Debian 12+).
# Needs only dpkg-deb, which every Ubuntu has. Install the result with:
#   sudo apt install ./acidsolitaire_1.2.0_all.deb
set -e
VERSION=1.2.0
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(mktemp -d)"
chmod 755 "$ROOT"
trap 'rm -rf "$ROOT"' EXIT

mkdir -p "$ROOT/DEBIAN" "$ROOT/usr/lib/acidsolitaire" "$ROOT/usr/bin" \
         "$ROOT/usr/share/applications" "$ROOT/usr/share/icons/hicolor/512x512/apps" \
         "$ROOT/usr/share/doc/acidsolitaire"
cp -r "$HERE/app" "$HERE/icons" "$ROOT/usr/lib/acidsolitaire/"
install -m 755 "$HERE/acidsolitaire" "$ROOT/usr/lib/acidsolitaire/acidsolitaire"
ln -s ../lib/acidsolitaire/acidsolitaire "$ROOT/usr/bin/acidsolitaire"
install -m 644 "$HERE/acidsolitaire.desktop" "$ROOT/usr/share/applications/acidsolitaire.desktop"
install -m 644 "$HERE/icons/acidsolitaire.png" "$ROOT/usr/share/icons/hicolor/512x512/apps/acidsolitaire.png"
install -m 644 "$HERE/app/legal.txt" "$ROOT/usr/share/doc/acidsolitaire/copyright" 2>/dev/null || \
  printf 'Copyright (C) 2026 robsquared\n' > "$ROOT/usr/share/doc/acidsolitaire/copyright"
find "$ROOT/usr" -type d -exec chmod 755 {} +
find "$ROOT/usr/lib/acidsolitaire/app" "$ROOT/usr/lib/acidsolitaire/icons" -type f -exec chmod 644 {} +

SIZE=$(du -sk "$ROOT/usr" | cut -f1)
cat > "$ROOT/DEBIAN/control" <<CONTROL
Package: acidsolitaire
Version: $VERSION
Section: games
Priority: optional
Architecture: all
Installed-Size: $SIZE
Depends: python3, python3-gi, gir1.2-gtk-3.0, gir1.2-webkit2-4.1 | gir1.2-webkit2-4.0, gstreamer1.0-plugins-base, gstreamer1.0-plugins-good
Maintainer: robsquared
Description: AcidSolitaire Collection - Solitaire, Freecell and Spider
 The AcidSolitaire Collection card games with the original art and sounds,
 Sparkle Hint, one-touch moves, the starfield win screen, photo-folder
 backgrounds and XML backup/restore.
CONTROL

dpkg-deb --root-owner-group --build "$ROOT" "$HERE/acidsolitaire_${VERSION}_all.deb"
echo "Built $HERE/acidsolitaire_${VERSION}_all.deb"
