#!/bin/bash
# Build one identical rendering probe against HEAD and the current source, then compare
# the original local resources with a relocated, self-contained packaged snapshot.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/WinShell-visual-check.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/baseline" "$WORK/current" "$WORK/empty-state" "$ROOT/build/verification/visual-baseline" "$ROOT/build/verification/visual-packaged"
BASE_REF="${WINSHELL_BASELINE_REF:-HEAD}"
BASE_SOURCE="$(git -C "$ROOT" ls-tree -d --name-only "$BASE_REF" | awk '$0 == "src" || $0 == "Sources" { print; exit }')"
[ -n "$BASE_SOURCE" ] || { echo "Baseline source tree missing" >&2; exit 1; }
git -C "$ROOT" archive "$BASE_REF" "$BASE_SOURCE" Package.swift | tar -x -C "$WORK/baseline"
cp -R "$ROOT/src" "$ROOT/Package.swift" "$WORK/current/"
for variant in baseline current; do
  TARGET="$(python3 - "$WORK/$variant/Package.swift" <<'PY'
import re, sys
print(re.search(r'path:\s*"([^"]+)"', open(sys.argv[1]).read()).group(1))
PY
)"
  cp "$ROOT/tests/VisualResourceProbe.swift" "$WORK/$variant/$TARGET/VisualResourceProbe.swift"
  cat > "$WORK/$variant/$TARGET/main.swift" <<'SWIFT'
import AppKit
let app = NSApplication.shared
WindowsAssets.registerFonts()
do {
    try VisualResourceProbe.render(to: URL(fileURLWithPath: CommandLine.arguments[1]))
} catch { fputs("Visual probe failed: \(error)\n", stderr); exit(1) }
SWIFT
  swift build --package-path "$WORK/$variant" -c release > "$WORK/$variant/build.log" 2>&1 || { tail -60 "$WORK/$variant/build.log"; exit 1; }
done
BASE="$(swift build --package-path "$WORK/baseline" -c release --show-bin-path)/WinShell"
CURRENT="$(swift build --package-path "$WORK/current" -c release --show-bin-path)/WinShell"
# Baseline reads the same resources as the installed application.
"$BASE" "$ROOT/build/verification/visual-baseline"
mkdir -p "$WORK/Probe.app/Contents/MacOS" "$WORK/Probe.app/Contents/Resources"
cp "$CURRENT" "$WORK/Probe.app/Contents/MacOS/WinShell"
cp "$ROOT/resources/Info.plist" "$WORK/Probe.app/Contents/Info.plist"
# A clone is fast on APFS; the resource hash verifier checks actual package bytes separately.
ditto --norsrc --noextattr --noqtn "$ROOT/build/WinShell.app/Contents/Resources/WindowsAssets" "$WORK/Probe.app/Contents/Resources/WindowsAssets"
if [ -d "$ROOT/build/WinShell.app/Contents/Resources/Assets" ]; then
  ditto --norsrc --noextattr --noqtn "$ROOT/build/WinShell.app/Contents/Resources/Assets" "$WORK/Probe.app/Contents/Resources/Assets"
fi
env WINSHELL_STATE="$WORK/empty-state" "$WORK/Probe.app/Contents/MacOS/WinShell" "$ROOT/build/verification/visual-packaged"
for appearance in light dark; do
  cmp "$ROOT/build/verification/visual-baseline/resources-$appearance.png" "$ROOT/build/verification/visual-packaged/resources-$appearance.png"
done
echo "Original and bundled resource renderings are byte-identical in light and dark mode."
