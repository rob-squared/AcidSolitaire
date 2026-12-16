#!/bin/sh
# Installs AcidSolitaire Collection for the current user (no root needed except for missing
# system packages). Works on Ubuntu, Xubuntu, Kubuntu, Mint, Debian and other GTK desktops.
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
DEST="${XDG_DATA_HOME:-$HOME/.local/share}/acidsolitaire-app"
BIN="$HOME/.local/bin"
APPS="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
ICONS="${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor/512x512/apps"

need=""
/usr/bin/python3 -c "import gi" 2>/dev/null || need="$need python3-gi"
/usr/bin/python3 - <<'PY' 2>/dev/null || need="$need gir1.2-webkit2-4.1"
import gi
try:
    gi.require_version("WebKit2", "4.1")
except ValueError:
    gi.require_version("WebKit2", "4.0")
from gi.repository import WebKit2
PY
if [ -n "$need" ]; then
  echo "AcidSolitaire needs:$need gstreamer1.0-plugins-good"
  if command -v apt-get >/dev/null 2>&1; then
    echo "Installing them with apt (you may be asked for your password)…"
    sudo apt-get install -y python3-gi gir1.2-gtk-3.0 gir1.2-webkit2-4.1 gstreamer1.0-plugins-base gstreamer1.0-plugins-good
  else
    echo "Please install them with your package manager, then run this again."
    exit 1
  fi
fi

mkdir -p "$DEST" "$BIN" "$APPS" "$ICONS"
rm -rf "$DEST/app"
cp -r "$HERE/app" "$HERE/icons" "$DEST/"
cp "$HERE/acidsolitaire" "$DEST/acidsolitaire"
chmod +x "$DEST/acidsolitaire"
ln -sf "$DEST/acidsolitaire" "$BIN/acidsolitaire"
cp "$HERE/icons/acidsolitaire.png" "$ICONS/acidsolitaire.png"
sed "s|^Exec=.*|Exec=$DEST/acidsolitaire|" "$HERE/acidsolitaire.desktop" > "$APPS/acidsolitaire.desktop"
command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "$APPS" >/dev/null 2>&1 || true
command -v gtk-update-icon-cache >/dev/null 2>&1 && gtk-update-icon-cache -q "${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor" >/dev/null 2>&1 || true

echo "Installed. Find \"AcidSolitaire Collection\" under Games in your applications menu,"
echo "or run: $DEST/acidsolitaire"
