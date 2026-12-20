#!/bin/bash
# Builds a self-contained app. The default local snapshot preserves this Mac's full resource set.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
PROFILE=local
if [ "${1:-}" = --profile ]; then PROFILE="${2:-}"; shift 2; fi
case "$PROFILE" in local|redistributable) ;; *) echo "Unknown resource profile: $PROFILE" >&2; exit 2;; esac
[ "$#" = 0 ] || { echo "Usage: $0 [--profile local|redistributable]" >&2; exit 2; }
ARCH="${WINSHELL_ARCH:-$(uname -m)}"
case "$ARCH" in arm64|x86_64) ARCHS=("$ARCH");; universal) ARCHS=(arm64 x86_64);; *) echo "Unsupported WINSHELL_ARCH=$ARCH" >&2; exit 2;; esac
OUT="$ROOT/build"; [ "$PROFILE" = local ] || OUT="$ROOT/build/$PROFILE"
mkdir -p "$OUT"
# Desktop/iCloud File Provider continually recreates FinderInfo on .app directories,
# invalidating strict signatures. Keep the real development app in the user's build cache
# and expose the usual build/WinShell.app as a shortcut. DMG/ZIP contain a real app directory.
BUILD_KEY="$(printf '%s' "$ROOT" | shasum -a 256 | cut -c1-16)"
CACHE="${WINSHELL_BUILD_CACHE:-$HOME/Library/Caches/WinShell/Builds}/$BUILD_KEY/$PROFILE"
mkdir -p "$CACHE"
APP="$CACHE/WinShell.app"
# Keep signing outside synced Desktop/iCloud folders: File Provider can attach FinderInfo
# again while codesign walks a large app even after recursive xattr removal.
TEMP="$(mktemp -d "${TMPDIR:-/tmp}/WinShell-build.XXXXXX")"
trap 'rm -rf "$TEMP"' EXIT
STAGED="$TEMP/WinShell.app"
mkdir -p "$STAGED/Contents/MacOS" "$STAGED/Contents/Resources"
R="$STAGED/Contents/Resources"
# Stage before compiling, so a missing or incomplete local snapshot fails immediately.
python3 -I scripts/resources.py stage --profile "$PROFILE" --destination "$R"
: > "$OUT/build.log"
BINS=()
for arch in "${ARCHS[@]}"; do
  if ! swift build -c release --arch "$arch" >> "$OUT/build.log" 2>&1; then
    tail -60 "$OUT/build.log"; echo "build failed (see $OUT/build.log)" >&2; exit 1
  fi
  BIN="$(swift build -c release --arch "$arch" --show-bin-path)/WinShell"
  [ -x "$BIN" ] || { echo "build failed: binary missing" >&2; exit 1; }
  BINS+=("$BIN")
done
if [ "${#BINS[@]}" = 1 ]; then
  cp "${BINS[0]}" "$STAGED/Contents/MacOS/WinShell"
else
  lipo -create "${BINS[@]}" -output "$STAGED/Contents/MacOS/WinShell"
fi
cp "$ROOT/resources/Info.plist" "$STAGED/Contents/Info.plist"
# Self-contained: the CLI, watchdog, recovery and importer travel inside the app.
mkdir -p "$R/scripts" "$R/recovery" "$R/watchdog"
install -m 755 scripts/winshell scripts/import-windows.sh "$R/scripts/"
install -m 644 scripts/peicons.py scripts/embedded_images.py "$R/scripts/"
install -m 755 recovery/emergency-restore.sh "$R/recovery/"; install -m 755 watchdog/winshell-watchdog.sh "$R/watchdog/"
install -m 644 LICENSE NOTICE "$R/"
install -m 644 docs/credits.md "$R/"
# App icon. Preferred: the Icon Composer icon (resources/AppIcon.icon) compiled by Xcode's actool,
# so macOS 26+ shows it full-size instead of on a grey plate. Fallback (no Xcode): PNG -> .icns.
if xcrun --find actool >/dev/null 2>&1 && xcrun actool --compile "$R" --app-icon AppIcon --platform macosx \
     --minimum-deployment-target 14.0 --output-partial-info-plist "$TEMP/icon-partial.plist" resources/AppIcon.icon >/dev/null 2>&1 \
   && [ -f "$R/Assets.car" ] && [ -f "$R/AppIcon.icns" ]; then
  :
else
  if [ ! -f build/AppIcon.icns ] || [ resources/AppIcon.png -nt build/AppIcon.icns ]; then
    rm -rf build/AppIcon.iconset; mkdir -p build/AppIcon.iconset
    for sz in 16 32 128 256 512; do
      sips -z $sz $sz resources/AppIcon.png --out build/AppIcon.iconset/icon_${sz}x${sz}.png >/dev/null
      sips -z $((sz*2)) $((sz*2)) resources/AppIcon.png --out build/AppIcon.iconset/icon_${sz}x${sz}@2x.png >/dev/null
    done
    iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns
  fi
  cp build/AppIcon.icns "$R/AppIcon.icns"
fi
plutil -lint "$STAGED/Contents/Info.plist" "$R/ResourceDefaults.plist"
for script in "$R/scripts/winshell" "$R/scripts/import-windows.sh" "$R/recovery/emergency-restore.sh" "$R/watchdog/winshell-watchdog.sh"; do bash -n "$script"; done
python3 -I scripts/resources.py verify --destination "$R"
# Finder tags/resource forks from imported artwork are not part of the asset bytes and
# make codesign reject an otherwise valid app. Remove them only from the staged copy.
xattr -cr "$STAGED"
codesign --force --sign - --identifier com.winshell.shell "$STAGED" >/dev/null
codesign --verify --deep --strict "$STAGED"
if [ "$PROFILE" = local ]; then
  mkdir -p "$TEMP/empty-state"
  WALLPAPER="$(/usr/libexec/PlistBuddy -c 'Print wallpaper' "$R/ResourceDefaults.plist" 2>/dev/null || true)"
  ARGS=(--resource-report)
  [ -z "$WALLPAPER" ] || ARGS+=(-wallpaper "$WALLPAPER")
  env PATH=/usr/bin:/bin:/usr/sbin:/sbin WINSHELL_STATE="$TEMP/empty-state" \
    "$STAGED/Contents/MacOS/WinShell" "${ARGS[@]}" > "$OUT/resource-check.json"
fi
rm -rf "$APP.previous"
[ ! -e "$APP" ] || mv "$APP" "$APP.previous"
if ! mv "$STAGED" "$APP"; then
  [ ! -e "$APP.previous" ] || mv "$APP.previous" "$APP"
  exit 1
fi
rm -rf "$APP.previous"
codesign --verify --deep --strict "$APP"
rm -rf "$OUT/WinShell.app"
ln -s "$APP" "$OUT/WinShell.app"
echo "built $APP ($(du -sh "$APP" | cut -f1))"
