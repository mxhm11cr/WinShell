**WinShell 0.1.0 — first public preview (experimental).** A Windows 11-style desktop for macOS that runs your
real Mac apps. It is a separate shell on top of macOS: nothing in the system is replaced, and
turning it off puts everything back exactly as it was.

### Install
1. Download **WinShell-0.1.0.dmg**, open it and drag **WinShell** to Applications.
2. Open WinShell. The first time, macOS may say the developer can't be verified:
   right-click WinShell → **Open** → **Open**.
3. Turn on **WinShell desktop**.

### If anything goes wrong
- Press **Ctrl + Option + Cmd + Esc** to return to the normal macOS desktop instantly.
- Or in Terminal: `bash ~/Library/Application\ Support/WinShell/emergency-restore.sh`
- WinShell restores macOS by itself if it crashes 3 times in a row.

### Requirements
macOS 14 Sonoma or later on an Apple silicon Mac (M1 or newer).

### Experimental
This is the first preview. Snap Layouts, Alt+Tab with previews, a real Task View, desktop icons,
Recycle Bin and notifications are not there yet and will come in the next releases.

### Not included
Windows icons, fonts, wallpapers and sounds are Microsoft's and are not distributed. WinShell can
import them from your own Windows 11 installation media (WinShell → Windows resources).

WinShell is not affiliated with or endorsed by Microsoft or Apple.

**Checksums:** see `WinShell-0.1.0.sha256`.
