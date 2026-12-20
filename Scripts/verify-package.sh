#!/bin/bash
# Verify the app extracted from the actual DMG, outside the checkout and without local assets.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VER="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$ROOT/Resources/Info.plist")"
DMG="${1:-$ROOT/dist/WinShell-$VER-Local.dmg}"
DMG="$(cd "$(dirname "$DMG")" && pwd)/$(basename "$DMG")"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/WinShell-package-check.XXXXXX")"
MOUNT="$WORK/mounted"
cleanup() { hdiutil detach "$MOUNT" -quiet 2>/dev/null || true; rm -rf "$WORK"; }
trap cleanup EXIT
mkdir -p "$MOUNT" "$WORK/clean-state" "$WORK/Installed Applications"
hdiutil verify "$DMG" >/dev/null
hdiutil attach -readonly -nobrowse -noautoopen -mountpoint "$MOUNT" "$DMG" >/dev/null
codesign --verify --deep --strict "$MOUNT/WinShell.app"
python3 -I "$ROOT/Scripts/resources.py" verify --destination "$MOUNT/WinShell.app/Contents/Resources"
ditto "$MOUNT/WinShell.app" "$WORK/Installed Applications/WinShell.app"
hdiutil detach "$MOUNT" -quiet
APP="$WORK/Installed Applications/WinShell.app"
codesign --verify --deep --strict "$APP"
python3 -I "$ROOT/Scripts/resources.py" verify --destination "$APP/Contents/Resources"
mkdir -p "$ROOT/build/verification"
REPORT="$ROOT/build/verification/packaged-resources.json"
# An argument-domain wallpaper preference simulates a fresh account's bundled setting,
# independently of any legacy absolute wallpaper path in this Mac's existing defaults.
WALLPAPER="$(/usr/libexec/PlistBuddy -c 'Print wallpaper' "$APP/Contents/Resources/ResourceDefaults.plist" 2>/dev/null || true)"
ARGS=(--resource-report)
[ -z "$WALLPAPER" ] || ARGS+=(-wallpaper "$WALLPAPER")
(cd "$WORK" && env PATH=/usr/bin:/bin:/usr/sbin:/sbin WINSHELL_STATE="$WORK/clean-state" \
  "$APP/Contents/MacOS/WinShell" "${ARGS[@]}" > "$REPORT")
python3 - "$REPORT" "$APP" <<'PY'
import json, sys
report = json.load(open(sys.argv[1]))
assert report['passed'], report
for key in ('support', 'windowsRoot', 'wallpaperLight', 'wallpaperDark', 'selectedWallpaper'):
    assert report[key].startswith(sys.argv[2] + '/Contents/Resources'), (key, report[key])
print('Packaged runtime passed: fonts, glyphs, Start, icons, Explorer assets, wallpaper, cursors, sounds and recovery files.')
PY
otool -L "$APP/Contents/MacOS/WinShell" > "$ROOT/build/verification/linked-libraries.txt"
if tail -n +2 "$ROOT/build/verification/linked-libraries.txt" | awk '{print $1}' | rg -v '^(/System/Library/|/usr/lib/)'; then
  echo "Unexpected external runtime dependency" >&2; exit 1
fi
echo "DMG verified after relocation; no Homebrew or local WindowsAssets required. Report: $REPORT"
