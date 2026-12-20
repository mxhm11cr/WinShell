#!/bin/bash
# Imports original Windows 11 shell resources for LOCAL use from a Windows 11 installation
# source the user owns: an official ISO, a mounted install USB/volume, or an install.wim/esd.
#
#   import-windows.sh [ISO | /Volumes/<USB> | install.wim | install.esd]
#   (no argument: first Windows install volume in /Volumes, else Cache/*.iso)
#
# Output (local Windows resource snapshot, usable by the local build pipeline):
#   ~/Library/Application Support/WinShell/WindowsAssets/
#     raw/        files as they are in the image (fonts, cursors, wallpapers, media, themes, .mun)
#     icons/<module>/<group>.ico   icon groups rebuilt from PE resources
#     manifest.txt                 source, edition, build, file counts
set -euo pipefail
STATE="${WINSHELL_STATE:-$HOME/Library/Application Support/WinShell}"
FINAL="$STATE/WindowsAssets"
WORK="$STATE/Cache/work"
HERE="$(cd "$(dirname "$0")" && pwd)"
PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
command -v wimlib-imagex >/dev/null && command -v python3 >/dev/null || { echo "needs: wimlib and python3 (brew install wimlib python)"; exit 1; }
mkdir -p "$STATE" "$WORK"
OUT="$(mktemp -d "$STATE/.WindowsAssets-import.XXXXXX")"
MNT=""
cleanup() {
  [ -z "$MNT" ] || hdiutil detach "$MNT" -quiet 2>/dev/null || true
  rm -rf "$OUT"
}
trap cleanup EXIT

src="${1:-}"
if [ -z "$src" ]; then
  for v in /Volumes/*; do [ -f "$v/sources/install.wim" ] || [ -f "$v/sources/install.esd" ] || [ -f "$v/sources/install.swm" ] && { src="$v"; break; }; done
  [ -z "$src" ] && src="$(ls "$STATE"/Cache/*.iso 2>/dev/null | head -1 || true)"
fi
[ -n "$src" ] || { echo "no Windows source found"; exit 1; }
echo "source: $src"
mkdir -p "$WORK" "$OUT"

# 1. Locate the install image.
case "$src" in
  *.iso|*.ISO)
    # Mount read-only and hidden instead of copying the ~6 GB image out of the ISO.
    MNT="$WORK/iso"; mkdir -p "$MNT"
    hdiutil attach -readonly -nobrowse -noautoopen -mountpoint "$MNT" "$src" >/dev/null
    WIM="$(ls "$MNT"/sources/install.wim "$MNT"/sources/install.esd "$MNT"/sources/install.swm 2>/dev/null | head -1 || true)";;
  *.wim|*.esd|*.swm) WIM="$src";;
  *) WIM="$(ls "$src"/sources/install.wim "$src"/sources/install.esd "$src"/sources/install.swm 2>/dev/null | head -1 || true)";;
esac
[ -f "$WIM" ] || { echo "install image not found"; exit 1; }
REF=(); case "$WIM" in *.swm) REF=(--ref="${WIM%.swm}*.swm");; esac

# 2. Pick an edition (Pro preferred; resources are the same across editions).
IDX="$(wimlib-imagex info "$WIM" ${REF[@]+"${REF[@]}"} 2>/dev/null | awk -F': *' '/^Index/{i=$2} /^Name/ && /Pro$/{print i; exit}')"
[ -n "$IDX" ] || IDX=1
BUILD="$(wimlib-imagex info "$WIM" "$IDX" ${REF[@]+"${REF[@]}"} 2>/dev/null | awk -F': *' '/^(Build|Major Version|Minor Version|Service Pack Build)/{printf "%s ", $2}')"
NAME="$(wimlib-imagex info "$WIM" "$IDX" ${REF[@]+"${REF[@]}"} 2>/dev/null | awk -F': *' '/^Name/{print $2; exit}')"
echo "edition: $NAME (index $IDX) build: $BUILD"

# 3. Extract the shell resource set.
LIST="$WORK/paths.txt"
cat > "$LIST" <<'EOF'
/Windows/Fonts/SegUIVar.ttf
/Windows/Fonts/segoeui*.ttf
/Windows/Fonts/seguisb.ttf
/Windows/Fonts/seguibl*.ttf
/Windows/Fonts/seguili.ttf
/Windows/Fonts/segoesl.ttf
/Windows/Fonts/SegoeIcons.ttf
/Windows/Fonts/segmdl2.ttf
/Windows/Fonts/seguiemj.ttf
/Windows/Fonts/seguisym.ttf
/Windows/Fonts/CascadiaCode.ttf
/Windows/Fonts/CascadiaMono.ttf
/Windows/Fonts/consola*.ttf
/Windows/Cursors
/Windows/Web
/Windows/Media
/Windows/Resources/Themes
/Windows/SystemResources
/Windows/explorer.exe
/Windows/ImmersiveControlPanel
/Windows/Branding
/Windows/regedit.exe
/Windows/System32/calc.exe
/Windows/System32/charmap.exe
/Windows/System32/osk.exe
/Windows/System32/eventvwr.exe
/Windows/System32/msinfo32.exe
/Windows/System32/Microsoft-Edge-WebView/msedge.dll
/Windows/System32/Microsoft-Edge-WebView/msedgewebview2.exe
/Windows/notepad.exe
/Windows/System32/imageres.dll
/Windows/System32/shell32.dll
/Windows/System32/ddores.dll
/Windows/System32/netshell.dll
/Windows/System32/pnidui.dll
/Windows/System32/SndVol.exe
/Windows/System32/notepad.exe
/Windows/System32/cmd.exe
/Windows/System32/taskmgr.exe
/Windows/System32/control.exe
/Windows/System32/mmres.dll
/Windows/System32/Taskbar.dll
/Windows/System32/Windows.UI.Shell.dll
/Windows/ImmersiveControlPanel/images
/Windows/ImmersiveControlPanel/SystemSettings.exe
/Windows/SystemApps/Microsoft.Windows.StartMenuExperienceHost_cw5n1h2txyewy
/Windows/SystemApps/MicrosoftWindows.Client.CBS_cw5n1h2txyewy
/Windows/SystemApps/MicrosoftWindows.Client.Core_cw5n1h2txyewy
/Windows/SystemApps/ShellExperienceHost_cw5n1h2txyewy
/Program Files/WindowsApps/*/Assets
/Program Files/WindowsApps/*/Images
/Program Files/WindowsApps/*/AppxManifest.xml
/Program Files (x86)/Microsoft/Edge/Application/msedge.exe
EOF
rm -rf "$OUT/raw"; mkdir -p "$OUT/raw"
echo "extracting shell resources (this reads a few hundred MB)…"
if ! wimlib-imagex extract "$WIM" "$IDX" ${REF[@]+"${REF[@]}"} @"$LIST" --dest-dir="$OUT/raw" --no-acls --no-attributes --nullglob --preserve-dir-structure > "$WORK/extract.log" 2>&1; then
  cat "$WORK/extract.log" >&2
  echo "Windows extraction failed; existing resources are unchanged" >&2; exit 1
fi

# 4. Rebuild icon groups from PE/MUN resource files.
rm -rf "$OUT/icons"; mkdir -p "$OUT/icons"
find "$OUT/raw" -type f \( -iname '*.mun' -o -iname '*.dll' -o -iname '*.exe' \) | while read -r f; do
  m="$(basename "$f")"; m="${m%.mun}"; m="${m%.*}"
  python3 -I "$HERE/peicons.py" "$f" "$OUT/icons/$m" 2>/dev/null || true
done
find "$OUT/icons" -type d -empty -delete
# Windows 11 Settings artwork: carved from the Settings resource pack, mapped by offset
# (offsets are those of build 26100; other builds keep the built-in fallbacks).
SP="$OUT/raw/Windows/SystemResources/Windows.UI.SettingsAppThreshold/Windows.UI.SettingsAppThreshold.pri"
if [ -f "$SP" ]; then
  python3 -I "$HERE/embedded_images.py" "$SP" "$OUT/embedded/SettingsApp" >/dev/null
  mkdir -p "$OUT/icons/settings"
  while read -r off name; do
    [ -f "$OUT/embedded/SettingsApp/png_$off.png" ] && cp "$OUT/embedded/SettingsApp/png_$off.png" "$OUT/icons/settings/$name.png"
  done <<'MAP'
7a17a8 home
7a0b00 system
7a21d8 bluetooth
7a1374 network
7a1038 personalization
7a23c4 apps
7a26ac accounts
7a0540 time
7a1e70 gaming
7a2934 accessibility
7a0cc8 privacy
7a0078 update
db0850 dev-headphones
d9f6bc dev-mouse
da5650 dev-keyboard
d825a4 dev-phone
db4648 dev-gamepad
d97170 dev-bluetooth
d7601c dev-laptop
MAP
fi
# Official app icons Microsoft publishes in its open-source repositories (not in the image).
mkdir -p "$OUT/icons/web"
curl -sfL -o "$OUT/icons/web/Calculator.png" https://raw.githubusercontent.com/microsoft/calculator/main/src/Calculator/Assets/CalculatorAppList.targetsize-256_altform-unplated.png || echo "  (Calculator icon download failed)"
curl -sfL -o "$OUT/icons/web/Terminal.ico" https://raw.githubusercontent.com/microsoft/terminal/main/res/terminal.ico || echo "  (Terminal icon download failed)"
# Embedded artwork (Windows 11 logo from branding, taskbar XAML images).
mkdir -p "$OUT/embedded"
for f in "$OUT"/raw/Windows/Branding/*/*.dll "$OUT"/raw/Windows/SystemApps/MicrosoftWindows.Client.Core_cw5n1h2txyewy/Taskbar.View.dll; do
  [ -f "$f" ] && python3 -I "$HERE/embedded_images.py" "$f" "$OUT/embedded/$(basename "${f%.*}")" || true
done

# 5. Manifest.
{
  echo "source: $src"; echo "edition: $NAME (index $IDX)"; echo "build: $BUILD"; echo "imported: $(date -u +%FT%TZ)"
  echo "fonts: $(find "$OUT/raw" -iname '*.ttf' | wc -l | tr -d ' ')"
  echo "cursors: $(find "$OUT/raw" -iname '*.cur' -o -iname '*.ani' | wc -l | tr -d ' ')"
  echo "wallpapers: $(find "$OUT/raw/Windows/Web" -iname '*.jpg' -o -iname '*.png' 2>/dev/null | wc -l | tr -d ' ')"
  echo "sounds: $(find "$OUT/raw" -iname '*.wav' | wc -l | tr -d ' ')"
  echo "icon groups: $(find "$OUT/icons" -iname '*.ico' | wc -l | tr -d ' ')"
} > "$OUT/manifest.txt"
cat "$OUT/manifest.txt"
for required in raw/Windows/Fonts/SegoeIcons.ttf raw/Windows/Web/Wallpaper/Windows/img0.jpg icons/imageres/4.ico; do
  [ -f "$OUT/$required" ] || { echo "Incomplete import: $required is missing; existing resources are unchanged" >&2; exit 1; }
done
rm -rf "$STATE/.WindowsAssets-previous"
[ ! -d "$FINAL" ] || mv "$FINAL" "$STATE/.WindowsAssets-previous"
if ! mv "$OUT" "$FINAL"; then
  [ ! -d "$STATE/.WindowsAssets-previous" ] || mv "$STATE/.WindowsAssets-previous" "$FINAL"
  exit 1
fi
rm -rf "$STATE/.WindowsAssets-previous"
echo "done: $FINAL"
