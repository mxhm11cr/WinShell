#!/bin/bash
# Builds build/WinShell.app (release, arm64) and ad-hoc signs it.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
if ! swift build -c release --arch arm64 > "$ROOT/build.log" 2>&1; then
  grep -E 'error' "$ROOT/build.log" | head -20; echo "build failed (see build.log)"; exit 1
fi
BIN="$(swift build -c release --arch arm64 --show-bin-path)/WinShell"
[ -x "$BIN" ] || { echo "build failed"; exit 1; }
APP="$ROOT/build/WinShell.app"
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/WinShell"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
# Self-contained: the CLI, watchdog, recovery and importer travel inside the app.
R="$APP/Contents/Resources"; mkdir -p "$R/Scripts" "$R/Recovery" "$R/Watchdog"
install -m 755 Scripts/winshell Scripts/import-windows.sh "$R/Scripts/"
install -m 644 Scripts/peicons.py Scripts/embedded_images.py "$R/Scripts/"
install -m 755 Recovery/emergency-restore.sh "$R/Recovery/"; install -m 755 Watchdog/winshell-watchdog.sh "$R/Watchdog/"
# App icon. Preferred: the Icon Composer icon (Resources/AppIcon.icon) compiled by Xcode's actool,
# so macOS 26+ shows it full-size instead of on a grey plate. Fallback (no Xcode): PNG -> .icns.
if xcrun --find actool >/dev/null 2>&1 && xcrun actool --compile "$R" --app-icon AppIcon --platform macosx \
     --minimum-deployment-target 14.0 --output-partial-info-plist build/icon-partial.plist Resources/AppIcon.icon >/dev/null 2>&1 \
   && [ -f "$R/Assets.car" ] && [ -f "$R/AppIcon.icns" ]; then
  :
else
  if [ ! -f build/AppIcon.icns ] || [ Resources/AppIcon.png -nt build/AppIcon.icns ]; then
    rm -rf build/AppIcon.iconset; mkdir -p build/AppIcon.iconset
    for sz in 16 32 128 256 512; do
      sips -z $sz $sz Resources/AppIcon.png --out build/AppIcon.iconset/icon_${sz}x${sz}.png >/dev/null
      sips -z $((sz*2)) $((sz*2)) Resources/AppIcon.png --out build/AppIcon.iconset/icon_${sz}x${sz}@2x.png >/dev/null
    done
    iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns
  fi
  cp build/AppIcon.icns "$R/AppIcon.icns"
fi
codesign --force --sign - --identifier com.winshell.shell "$APP" >/dev/null
echo "built $APP ($(du -sh "$APP" | cut -f1))"
