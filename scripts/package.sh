#!/bin/bash
# Builds a release: dist/WinShell-<version>.dmg (drag-to-Applications), a .zip of the app, and
# SHA-256 checksums. Default: complete local resource snapshot, marked Local.
#
#   scripts/package.sh            ad-hoc signed (local / testing)
#   SIGN_ID="Developer ID Application: Name (TEAMID)" NOTARY_PROFILE=<keychain profile> scripts/package.sh
#                                 Developer ID signed + notarized + stapled (no Gatekeeper warning)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
PROFILE=local
if [ "${1:-}" = --profile ]; then PROFILE="${2:-}"; shift 2; fi
case "$PROFILE" in local|redistributable) ;; *) echo "Unknown resource profile: $PROFILE" >&2; exit 2;; esac
[ "$#" = 0 ] || { echo "Usage: $0 [--profile local|redistributable]" >&2; exit 2; }
bash scripts/build.sh --profile "$PROFILE"
APP="build/WinShell.app"
[ "$PROFILE" = local ] || APP="build/$PROFILE/WinShell.app"
APP="$(cd "$APP" && pwd -P)"
VER="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Contents/Info.plist")"
NAME="WinShell-$VER"
[ "$PROFILE" != local ] || NAME="$NAME-Local"
DIST="$ROOT/dist"
mkdir -p "$DIST"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/WinShell-package.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
STAGE="$WORK/dmg"; mkdir -p "$STAGE"

if [ -n "${SIGN_ID:-}" ]; then
  codesign --force --deep --options runtime --timestamp --sign "$SIGN_ID" "$APP"
fi
codesign --verify --deep --strict "$APP"

ditto --norsrc --noextattr --noqtn "$APP" "$STAGE/WinShell.app"
ln -s /Applications "$STAGE/Applications"
cat > "$STAGE/Read me first.txt" <<TXT
WinShell $VER — a Windows 11-style desktop shell for macOS

1. Drag WinShell to Applications.
2. Open WinShell (first time: right-click > Open if macOS says the developer can't be verified).
3. Turn on "WinShell desktop". Turn it off the same way, and everything comes back as it was.

Emergency restore at any time: Ctrl + Option + Cmd + Esc
or in Terminal: bash ~/Library/Application\ Support/WinShell/emergency-restore.sh

Official downloads: https://github.com/mxhm11cr/WinShell/releases
TXT
if [ "$PROFILE" = local ]; then
  cat >> "$STAGE/Read me first.txt" <<TXT

This local build contains the complete original resource snapshot: icons, fonts,
cursors, wallpapers, sounds and styles. No resource import or setup is required.
WinShell is an independent, non-commercial project. Original Windows resources are
credited to Microsoft and their respective rights holders. See Credits.txt.
TXT
else
  cat >> "$STAGE/Read me first.txt" <<TXT

This redistributable profile contains only resources recorded in Redistribution.json
plus WinShell's own artwork. Personal Windows imports are excluded from this profile.
TXT
fi
cp docs/credits.md "$STAGE/Credits.txt"
python3 -I scripts/resources.py verify --destination "$STAGE/WinShell.app/Contents/Resources"
codesign --verify --deep --strict "$STAGE/WinShell.app"

hdiutil create -volname "WinShell $VER" -srcfolder "$STAGE" -fs HFS+ -format UDZO -imagekey zlib-level=9 -ov "$WORK/$NAME.dmg" >/dev/null
if [ -n "${SIGN_ID:-}" ]; then codesign --sign "$SIGN_ID" --timestamp "$WORK/$NAME.dmg"; fi
if [ -n "${NOTARY_PROFILE:-}" ]; then
  [ -n "${SIGN_ID:-}" ] || { echo "NOTARY_PROFILE requires SIGN_ID" >&2; exit 1; }
  xcrun notarytool submit "$WORK/$NAME.dmg" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$WORK/$NAME.dmg"
  xcrun stapler staple "$APP"
  xcrun stapler validate "$APP"
fi
ditto -c -k --keepParent "$APP" "$WORK/$NAME.zip"
(cd "$WORK" && shasum -a 256 "$NAME.dmg" "$NAME.zip" > "$NAME.sha256")
hdiutil verify "$WORK/$NAME.dmg" >/dev/null
mv "$WORK/$NAME.dmg" "$WORK/$NAME.zip" "$WORK/$NAME.sha256" "$DIST/"
echo "release files:"; ls -lh "$DIST/$NAME".*
