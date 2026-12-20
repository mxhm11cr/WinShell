**WinShell 0.1.0 — first public preview (experimental).** A Windows 11-style desktop for macOS that runs your
real Mac apps. It is a separate shell on top of macOS: nothing in the system is replaced, and
turning it off puts everything back exactly as it was.

### Install
1. Download **WinShell-0.1.0-Local.dmg**, open it and drag **WinShell** to Applications.
2. Open WinShell. The first time, macOS may say the developer can't be verified:
   right-click WinShell → **Open** → **Open**.
3. Turn on **WinShell desktop**.

All original icons, Segoe fonts, cursors, wallpapers, sounds, taskbar/Start artwork and File Explorer
assets are bundled. No Windows ISO, resource import, manual file copying, font installation or
Homebrew is required. `Local` identifies the complete tested snapshot, which also works on a Mac
without the build machine's resource folder.

### Completed packaging
- Self-contained app, DMG and ZIP with 6,544 original resource files; no generic asset replacements.
- Portable wallpaper settings and bundled appearance defaults, preserving existing user preferences.
- Verified after relocation with an empty resource state and system-only PATH.
- Original and bundled font/icon/glyph renderings are byte-identical in light and dark mode.
- Normal shell activation, Explorer, Start, Quick Settings, calendar and actual macOS restoration tested.
- Existing emergency recovery and watchdog preserved; nine regression tests pass.

### If anything goes wrong
- Press **Ctrl + Option + Cmd + Esc** to return to the normal macOS desktop instantly.
- Or in Terminal: `bash ~/Library/Application\ Support/WinShell/emergency-restore.sh`
- WinShell restores macOS by itself if it crashes 3 times in a row.

### Requirements
macOS 14 Sonoma or later on an Apple silicon Mac (M1 or newer).

### Experimental
This is the first preview. Snap Layouts, Alt+Tab with previews, a real Task View, desktop icons,
Recycle Bin and notifications are not there yet and will come in the next releases.

### Resource review
Original Windows resources retain their original rights. The separate redistribution review is in
`Resource distribution.txt` inside the DMG and `Documentation/RESOURCE_DISTRIBUTION.md` in the source.

WinShell is not affiliated with or endorsed by Microsoft or Apple.

**Checksums:** see `WinShell-0.1.0-Local.sha256`. The ZIP contains the same complete application.
