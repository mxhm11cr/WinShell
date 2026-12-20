# WinShell 0.1.0

**The Windows 11 desktop experience for macOS — first public preview.**

WinShell brings a Windows 11-style taskbar, Start menu, File Explorer, Settings and system
flyouts to your Mac while keeping your existing Mac applications. It is a native desktop
shell built with Swift and AppKit. Your apps, files and underlying operating system remain
macOS; WinShell provides the desktop interface you interact with.

Turn it on from the WinShell app to use the complete desktop. Turn it off to return to your
original Dock, menu bar, desktop icons and wallpaper.

## What's included

- **Taskbar:** centered or left-aligned layout, Start and Search, pinned and running apps,
  active-app indicators, app grouping, context menus and one taskbar per display.
- **Start and Search:** pinned apps, an alphabetical app list, recommended recent files, and
  search across applications, documents and supported settings. Start keeps its slide-up animation.
- **File Explorer:** Home and Quick access, This PC with drive letters and storage information,
  tabs, an address bar, search, list/icon views, and file operations such as copying, moving,
  renaming and sending files to the macOS Trash. Folder navigation can open Explorer instead of Finder.
- **Settings:** Windows 11-style pages for System, Bluetooth & devices, Network & internet,
  Personalization, Apps, Accounts, Time & language, Accessibility, Privacy & security and updates.
  Supported controls work with macOS, with native settings shortcuts where appropriate.
- **Quick Settings:** Wi-Fi networks and connection controls, paired Bluetooth devices,
  volume/mute, audio output selection, supported display brightness controls and battery status.
  Energy saver, Night light, Focus and accessibility tiles open their corresponding macOS settings.
- **System tray and calendar:** live Wi-Fi, volume and battery indicators, the clock and a
  locale-aware calendar flyout. Scrolling over the tray audio control adjusts the volume.
- **Personalization:** light/dark appearance, accent colors, original wallpapers, taskbar
  options and Windows counterpart icons for supported Mac applications.
- **WinShell control center:** choose which desktop elements WinShell replaces, turn the
  shell on or off, manage optional permissions, and access recovery and logs.
- **Sign-in integration:** while enabled, WinShell starts after sign-in and can match the
  macOS wallpaper to the shell wallpaper during startup.

## Complete original resource build

This release contains the complete tested resource snapshot: **6,544 resource files**,
including original Windows icons and graphical artwork, Segoe typography and Fluent glyphs,
cursors, wallpapers, sounds, Start/taskbar resources, Explorer assets and visual style resources.
Existing shell animations, transparency and visual styling are preserved.

**No Windows ISO, resource import, font installation, manual asset copying or Homebrew is
required.** Everything needed by the packaged appearance is inside the application bundle.
The `Local` suffix identifies this complete resource snapshot; it does not require the build
machine's resource folder or any developer-specific path on your Mac.

## Installation and requirements

- **macOS 14 Sonoma or later**, on an **Apple silicon Mac (M1 or newer)**.
- This preview has been tested on a MacBook Air M1 with 8 GB RAM. Intel execution has not been verified.

1. Download **WinShell-0.1.0-Local.dmg** and open it.
2. Drag **WinShell** to **Applications**, then open the application.
3. Turn on **WinShell desktop**. No additional resource setup is needed.

The preview is ad-hoc signed and is not notarized with an Apple Developer ID, so macOS may
show an unidentified-developer warning on first launch.

macOS may request Location access for Wi-Fi network names and Bluetooth access for device
lists when those features are opened. Individual-window control is optional and can be
enabled through **WinShell → Startup & desktop → Window control** using Accessibility access.

## Turning it off and recovery

Open WinShell, or **Start → Settings → WinShell**, and switch off **WinShell desktop**.
The original macOS desktop settings are restored from their backups.

Emergency recovery is available independently of the main interface:

- Press **Ctrl + Option + Cmd + Esc**.
- Or run: `bash "$HOME/Library/Application Support/WinShell/emergency-restore.sh"`.
- The watchdog restores macOS after three consecutive fast startup failures and monitors
  the shell heartbeat for an unresponsive interface.

The standalone recovery mechanism and watchdog are retained in this release. Actual recovery
was tested, including restoration of all managed preferences and the original wallpaper store.

## Preview status and verification

This is an experimental first release. Snap Layouts, Alt+Tab previews, a Windows-style virtual
desktop system, desktop icons/Recycle Bin and a notification center are not implemented yet.
Task View currently opens macOS Mission Control. Some Settings controls open native macOS pages.

The packaged app was tested after relocation with an empty resource state. Its fonts, icons
and glyph samples matched the original local rendering byte-for-byte in light and dark mode.
Resource hashes, app signatures, normal shell activation and recovery were checked; the
resource, recovery and draft-release regression suite passes **12 tests**.

## Credits and license

WinShell is an **independent, non-commercial project** developed by Leminos (mxhm11cr),
without affiliation, endorsement or sponsorship from Microsoft Corporation or Apple Inc.

All rights to original Windows icons, fonts, cursors, wallpapers, sounds, visual styles,
Start/taskbar artwork, File Explorer resources and other Microsoft materials remain with
Microsoft and their respective rights holders. These resources are credited to their
original creators and are not relicensed under WinShell's Apache-2.0 license.

Original WinShell source code and documentation are licensed under **Apache-2.0**.
Windows is a trademark of Microsoft Corporation; macOS and Finder are trademarks of Apple Inc.
Full acknowledgments are in **Credits.txt** inside the DMG and **docs/credits.md** in the repository.

## Release files

- **WinShell-0.1.0-Local.dmg** — complete application and drag-to-Applications installer layout.
- **WinShell-0.1.0-Local.zip** — the same complete application in a ZIP archive.
- **WinShell-0.1.0-Local.sha256** — SHA-256 checksums for both downloads.

Please report issues in this repository with your macOS version, Mac model, reproduction
steps and relevant WinShell logs. Remove personal information from logs before sharing them.
