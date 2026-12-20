#!/bin/bash
# Builds a release: dist/WinShell-<version>.dmg (drag-to-Applications), a .zip of the app, and
# SHA-256 checksums. Contains only WinShell's own code and artwork — never Windows resources.
#
#   Scripts/package.sh            ad-hoc signed (local / testing)
#   SIGN_ID="Developer ID Application: Name (TEAMID)" NOTARY_PROFILE=<keychain profile> Scripts/package.sh
#                                 Developer ID signed + notarized + stapled (no Gatekeeper warning)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
bash Scripts/build.sh
APP="build/WinShell.app"
VER="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Contents/Info.plist")"
NAME="WinShell-$VER"
DIST="$ROOT/dist"; STAGE="$ROOT/build/dmg"
rm -rf "$STAGE" "$DIST/$NAME".*; mkdir -p "$STAGE" "$DIST"

if [ -n "${SIGN_ID:-}" ]; then
  codesign --force --deep --options runtime --timestamp --sign "$SIGN_ID" "$APP"
fi
codesign --verify --deep --strict "$APP"

cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
cat > "$STAGE/Read me first.txt" <<TXT
WinShell $VER — a Windows 11-style desktop shell for macOS

1. Drag WinShell to Applications.
2. Open WinShell (first time: right-click > Open if macOS says the developer can't be verified).
3. Turn on "WinShell desktop". Turn it off the same way, and everything comes back as it was.

Emergency restore at any time: Ctrl + Option + Cmd + Esc
or in Terminal: bash ~/Library/Application\ Support/WinShell/emergency-restore.sh

Windows icons, fonts, wallpapers and sounds are not included. Import them from your own
Windows 11 installation media in WinShell > Windows resources.

Official downloads: https://github.com/mxhm11cr/WinShell/releases
TXT

hdiutil create -volname "WinShell $VER" -srcfolder "$STAGE" -fs HFS+ -format UDZO -imagekey zlib-level=9 -ov "$DIST/$NAME.dmg" >/dev/null
if [ -n "${SIGN_ID:-}" ]; then codesign --sign "$SIGN_ID" --timestamp "$DIST/$NAME.dmg"; fi
if [ -n "${NOTARY_PROFILE:-}" ]; then
  xcrun notarytool submit "$DIST/$NAME.dmg" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$DIST/$NAME.dmg"
fi
(cd build && ditto -c -k --keepParent WinShell.app "$DIST/$NAME.zip")
(cd "$DIST" && shasum -a 256 "$NAME.dmg" "$NAME.zip" > "$NAME.sha256")
echo "release files:"; ls -lh "$DIST/$NAME".*
