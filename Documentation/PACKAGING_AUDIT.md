# WinShell packaging audit — 20 December 2026

The complete build is `dist/WinShell-0.1.0-Local.dmg` (about 429 MiB), with a ZIP and SHA-256
checksums alongside it. Its ordinary application bundle includes every local resource file.
The destination user does not import resources, install fonts, copy asset directories, install
Homebrew, or configure resource paths. The existing WinShell desktop on/off control is preserved.

## Installation inspected

- Authoritative checkout: the project root. The nested untracked `WinShell/` copy initially had
  identical source and scripts; it was left untouched, as were the user's images and video.
- Existing application: `~/Applications/WinShell.app`. No WinShell process or session agent was
  running at the start. Its resources came from `~/Library/Application Support/WinShell/WindowsAssets`.
- Windows source metadata: Windows 11 Pro, build 26100. The imported source volume is historical
  provenance, not a runtime dependency. The existing manifest is stale relative to the actual files.
- A stale `source-root` file pointed into another application's scratch workspace. The packaged
  runtime no longer retains that source checkout pointer. Application resources resolve relative
  to the executable's bundle; standalone development execution discovers the checkout by structure.
- The installed wallpaper preference contained an absolute home-directory path. New saved
  preferences use portable resource identifiers; older preferences remain compatible after relocation.

## Complete resource inventory

The source and bundle contain **6,544 resource files, 942,376,408 bytes** (898.7 MiB logical size).
Every resource's relative path, size and SHA-256 is checked. Only `.DS_Store` and extended Finder
metadata are excluded; original asset bytes are unchanged.

| Resource group | Actual inventory |
| --- | --- |
| Extracted icons | 2,698 ICO + 20 PNG in `WindowsAssets/icons`; 2,705 ICO across the complete snapshot |
| Fonts | 50 TTF across the snapshot; the 19 top-level Windows fonts used by the original app are process-registered |
| Cursors | 183 CUR + 6 ANI + 17 SVG in the cursor directory |
| Wallpapers | 36 JPEG under Windows/Web; the existing picker exposes the same 20 images under Web/Wallpaper |
| Sounds | 92 WAV across the snapshot; 80 WAV in Windows/Media, plus the original RAW/MIDI files |
| Embedded artwork | 1,219 PNG + 36 SVG, including branding, taskbar, Start, Settings and shell artwork |
| Themes and source resource packs | All existing MSSTYLES, THEME, DLL, EXE, PRI, MUN and associated resources preserved |
| User overrides | Complete Assets folder preserved; currently contains its existing README |

`Contents/Resources/ResourceInventory.json` contains the complete packaged resource inventory.
The detailed local source audit is generated at `build/local/resource-audit.json`.
All 42 icon references checked by the packaged runtime decode successfully; no required icon
reference in the source audit was missing.

## Changes implemented

- Default build and packaging snapshot the complete local WindowsAssets and Assets automatically.
  Missing local imports or referenced icons fail the build rather than silently producing a
  different interface. A selected custom wallpaper is bundled automatically if needed.
- User overrides take priority per file, followed by bundled resources. Partial overrides do not
  hide packaged fonts, wallpapers, icons or branding. No Windows artwork is replaced or redesigned.
- Appearance defaults are registered without overwriting the destination user's preferences.
  Exported pins use application identifiers; recent files, source paths, backups and logs are excluded.
- Font registration occurs before creating shell UI. Rendering, animation, material, tint,
  transparency and shell interaction implementations are retained.
- Runtime CLI, importer, icon extraction helpers, standalone recovery, watchdog, app icon and
  license notices are bundled. Swift development execution can locate support scripts too.
- App assembly is staged; failed builds preserve the previous app. Default architecture follows
  the host, with explicit arm64, x86_64 and universal build options.
- Signing occurs outside synced Desktop folders, where File Provider was repeatedly recreating
  FinderInfo and invalidating signatures. `build/WinShell.app` links to the real app in the build
  cache. The DMG and ZIP contain a real app directory, with no link to that cache.
- Package generation verifies resources and signatures, creates checksums, and verifies the DMG.
  The notarization branch also staples the app before generating its ZIP; Developer ID credentials
  were not available, so signing/notarization with a Developer ID remains untested.
- The optional importer stages a new import before replacing a working one, propagates extraction
  failures, retains Settings embedded artwork, and no longer requires unused sevenzip. The importer
  is optional developer/maintenance functionality; it is not part of first-run setup.
- CI explicitly uses the separate redistributable profile and runs resource/recovery regression
  checks. It cannot accidentally upload the full local snapshot.

## Verification completed

1. Release build for this Apple Silicon Mac, strict ad-hoc signature verification and plist/shell
   validation passed.
2. All 6,544 original files matched their source hashes after staging, packaging, mounting and copying.
3. The final DMG was verified, mounted read-only, copied into a different path containing spaces,
   unmounted, and executed with an empty state directory and a system-only PATH. Font, Fluent glyph,
   Start logo, cursor, wallpaper, sound, icon and recovery-support checks passed. Selected wallpaper
   and resource roots resolved inside the relocated application.
4. The ZIP was separately extracted and its app structure, strict signature, resource inventory and
   final executable were checked. Checksums for both artifacts were verified.
5. The same rendering probe was compiled against unmodified HEAD and current source. Its original
   local-resource rendering and isolated bundled-resource rendering were **byte-identical in both
   light and dark mode**, covering typography, app/Explorer/Settings icons, Start, Task View, tray
   glyphs, cursors and wallpaper samples. Results are under `build/verification/visual-*`.
6. The complete app was installed at the normal `~/Applications/WinShell.app` location. Normal
   activation through its existing control enabled the session agent, healthy shell heartbeat,
   Dock/menu-bar/desktop suppression and wallpaper matching. Settings, File Explorer, Start,
   Quick Settings and calendar were opened and inspected. No optional permissions were granted.
7. The actual standalone emergency recovery restored all four managed preferences to their exact
   pre-test state, restored the native wallpaper store byte-for-byte, removed the enabled marker,
   consumed backups and removed the session agent. The app was visually verified as off afterward.
8. Nine regression tests passed, including type-preserving/idempotent emergency recovery,
   watchdog auto-restore after three failures, exact snapshot copying, tampering detection,
   portable/custom wallpaper, missing imports, symlink rejection and release-profile isolation.
9. Bundled recovery and watchdog are byte-identical to their original source. Installed support
   files match the final checkout. Linked runtime libraries are exclusively Apple system libraries.

This is targeted resource and shell smoke verification on the current Mac, not an exhaustive test
of every file operation, optional permission, connected device or Intel hardware.

## Final local state and separate review

The complete application is installed in `~/Applications/WinShell.app`. The original application
is preserved at `~/Library/Caches/WinShell/Verification/Original Installation/WinShell.app`.
The shell was returned to its initial off state after testing; the existing WinShell desktop
toggle activates the full experience. Local imports and existing preferences are retained.

No original asset was omitted from the complete local app or DMG. Resources whose redistribution
authorization remains unestablished are listed separately in
[RESOURCE_DISTRIBUTION.md](RESOURCE_DISTRIBUTION.md), also included in the DMG as
`Resource distribution.txt`. The separate redistributable profile deliberately omits unreviewed
personal Windows imports. Its visual fallback is not the complete local build delivered here.
