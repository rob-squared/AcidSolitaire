#!/bin/sh
# Removes the per-user install made by install.sh. Your saved games, stats and settings are kept
# in ~/.local/share/acidsolitaire unless you pass --all.
D="${XDG_DATA_HOME:-$HOME/.local/share}"
rm -rf "$D/acidsolitaire-app" "$HOME/.local/bin/acidsolitaire" "$D/applications/acidsolitaire.desktop" \
       "$D/icons/hicolor/512x512/apps/acidsolitaire.png"
if [ "$1" = "--all" ]; then
  rm -rf "$D/acidsolitaire" "${XDG_CACHE_HOME:-$HOME/.cache}/acidsolitaire" "${XDG_CONFIG_HOME:-$HOME/.config}/acidsolitaire"
  echo "Removed AcidSolitaire and its saved games and settings."
else
  echo "Removed AcidSolitaire. Saved games and settings were kept (run with --all to remove them too)."
fi
