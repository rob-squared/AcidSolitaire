#!/bin/sh
# Rebuilds macosx-ppc/Resources/AcidSolitaire.rsrc (menus, dialogs and assets for the Mac OS X build)
# with Retro68's Rez. Run after changing mac68k/AcidSolitaire.r or re-running make_assets.py.
#   mac68k/tools/make_osx_rsrc.sh [path to Retro68-build/toolchain]
set -e
HERE=$(cd "$(dirname "$0")/.." && pwd)
TOOLCHAIN=${1:-$HOME/Retro68-build/toolchain}
TMP=$(mktemp -d)
sed "s#@ASSET_DIR@#$HERE#g" "$HERE/Assets.r.in" > "$TMP/Assets.r"
printf '#include "AcidSolitaire.r"\n#include "Assets.r"\n' > "$TMP/all.r"
(cd "$TMP" && "$TOOLCHAIN/bin/Rez" all.r -I"$HERE" -I"$TMP" -I"$TOOLCHAIN/m68k-apple-macos/RIncludes" -o AcidSolitaire.rsrc)
# Rez writes the resource fork to .rsrc/; on Mac OS X that's the data-fork resource file we want.
cp "$TMP/.rsrc/AcidSolitaire.rsrc" "$HERE/../macosx-ppc/Resources/AcidSolitaire.rsrc"
rm -rf "$TMP"
echo "wrote macosx-ppc/Resources/AcidSolitaire.rsrc"
