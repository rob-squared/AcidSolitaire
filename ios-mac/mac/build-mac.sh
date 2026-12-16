#!/bin/bash
# Builds a signed, notarized, Universal (Apple Silicon + Intel) Mac app ready to share.
#
# One-time setup (see README.md, "Mac version"):
#   1. Join the Apple Developer Program and sign in to Xcode with that Apple ID.
#   2. Store notary credentials in your keychain:
#        xcrun notarytool store-credentials AcidSolitaireNotary \
#          --apple-id you@example.com --team-id ABCDE12345 --password <app-specific-password>
#
# Then run from the project folder:
#   TEAM_ID=ABCDE12345 ./mac/build-mac.sh
#
# Result: build/mac/AcidSolitaire-mac.zip — unzip it and the app opens on any Mac (macOS 14+)
# without Gatekeeper warnings.
set -euo pipefail

TEAM_ID="${TEAM_ID:?Set TEAM_ID to your 10-character Apple Developer team ID}"
PROFILE="${NOTARY_PROFILE:-AcidSolitaireNotary}"

cd "$(dirname "$0")/.."
OUT="build/mac"
ARCHIVE="$OUT/AcidSolitaire.xcarchive"
EXPORT="$OUT/export"
APP="$EXPORT/AcidSolitaire.app"
rm -rf "$OUT"
mkdir -p "$OUT"

echo "==> Archiving (Mac Catalyst, Release, Universal)"
xcodebuild archive \
  -project AcidSolitaire.xcodeproj \
  -scheme AcidSolitaire \
  -configuration Release \
  -destination 'generic/platform=macOS,variant=Mac Catalyst' \
  -archivePath "$ARCHIVE" \
  -allowProvisioningUpdates \
  DEVELOPMENT_TEAM="$TEAM_ID"

echo "==> Exporting with your Developer ID certificate"
sed "s/YOUR_TEAM_ID/$TEAM_ID/" mac/ExportOptions.plist > "$OUT/ExportOptions.plist"
xcodebuild -exportArchive \
  -archivePath "$ARCHIVE" \
  -exportOptionsPlist "$OUT/ExportOptions.plist" \
  -exportPath "$EXPORT" \
  -allowProvisioningUpdates

echo "==> Checking the architectures (expect arm64 and x86_64)"
lipo -archs "$APP/Contents/MacOS/AcidSolitaire"

echo "==> Sending to Apple's notary service (usually a few minutes)"
ditto -c -k --keepParent "$APP" "$OUT/notarize.zip"
xcrun notarytool submit "$OUT/notarize.zip" --keychain-profile "$PROFILE" --wait
rm -f "$OUT/notarize.zip"

echo "==> Stapling the notarization ticket to the app"
xcrun stapler staple "$APP"

echo "==> Verifying with Gatekeeper"
spctl --assess --type execute --verbose=2 "$APP"

ditto -c -k --keepParent "$APP" "$OUT/AcidSolitaire-mac.zip"
echo
echo "Done: $OUT/AcidSolitaire-mac.zip"
