<p align="center"><img src="assets/branding/winshell-icon.png" width="128" alt="WinShell icon"></p>
<h1 align="center">WinShell</h1>
<p align="center"><strong>The Windows 11 desktop for macOS</strong><br>Your Mac, your apps — with the taskbar, Start and Explorer you already know.</p>
<p align="center"><img src="assets/branding/release-badge.svg" alt="Release 0.1.0"> <img src="assets/branding/platform-badge.svg" alt="macOS 14 or later on Apple silicon"> <img src="assets/branding/status-badge.svg" alt="Status: experimental"></p>

WinShell replaces the macOS desktop experience with a native Windows 11-style shell. The taskbar, Start, Search, system tray, Quick Settings, File Explorer and Settings all run on top of macOS and drive your **real Mac apps**, your Wi‑Fi, audio devices and battery. It is not a theme, a virtual machine or a web page: it is a native Swift/AppKit shell that sits on macOS' own window server.

Built for everyone who comes to the Mac from Windows, or who simply prefers the Windows way of working: a taskbar with every open app, a Start menu, Explorer with drive letters, and Quick Settings exactly where your hands expect them. After a restart WinShell starts right after you sign in, so in day-to-day use the macOS Dock, menu bar and desktop stay out of sight.

> **Experimental preview:** WinShell 0.1.0 is the first public preview. The shell is usable every day on the tested Mac, but some Windows features are still missing or simplified, and they will be added and refined in upcoming releases. Everything WinShell changes is backed up and can be undone at any time — see [Safety and recovery](#safety-and-recovery).

Please search existing [issues](https://github.com/mxhm11cr/WinShell/issues) before opening a report, and include your macOS version and the WinShell log described in [SUPPORT.md](SUPPORT.md).

[Download 0.1.0 — complete resource build](https://github.com/mxhm11cr/WinShell/releases/download/v0.1.0/WinShell-0.1.0-Local.dmg) · [Getting started](#getting-started) · [Features](#features) · [Screenshots](#screenshots) · [Safety](#safety-and-recovery) · [How it works](#how-it-works) · [FAQ](#faq) · [Roadmap](#roadmap)

> **Official downloads only:** get WinShell from [this repository's Releases page](https://github.com/mxhm11cr/WinShell/releases). Do not download WinShell from other websites or mirrors.

## See it running

https://github.com/user-attachments/assets/c933fdb3-166f-4964-afbf-940d62d43aa6

[Watch the full video](assets/videos/winshell-demo.mp4) — File Explorer with drives, the Windows 11 Settings app and the WinShell control center, recorded on a MacBook Air M1 (8 GB).

## Features

- **Taskbar** — centered Start and Search, pinned and running apps grouped per app, active-app indicators, right-click menus with the app's real windows, pin/unpin, close and force quit; one taskbar per display.
- **Start** — pinned apps, all apps, Recommended recent files and instant search, opening with the Windows 11 slide-up animation.
- **Search** — apps, settings and documents in one box.
- **System tray** — live Wi‑Fi signal, volume and battery icons in the Segoe Fluent style, clock and calendar flyout; scroll over the icons to change the volume.
- **Quick Settings** — Wi‑Fi with a real network scan and connect/disconnect (CoreWLAN), Bluetooth devices, sound output switching and volume (CoreAudio), battery with time remaining, energy saver, night light, do not disturb and accessibility.
- **File Explorer** — Home with Quick access, This PC with drive letters and free space, tabs, address bar, search, list and icon views. Can open instead of Finder windows.
- **Settings** — a Windows 11 Settings app for System, Bluetooth & devices, Network & internet (including Wi‑Fi details), Personalization (background, colors, taskbar), Apps, Accounts, Time & language, Accessibility, Privacy & security and Windows Update (macOS updates). Can open instead of System Settings.
- **WinShell app** — one switch to turn the Windows desktop on or off, and options for what WinShell replaces: Dock, menu bar, desktop icons, wallpaper, Finder and System Settings.
- **Starts with your Mac** — after a restart WinShell takes over right after sign-in, with its own wallpaper matched to the macOS one, so the macOS desktop is hidden in most places.
- **Light on resources** — a single native process plus a small watchdog; tested on a MacBook Air M1 with 8 GB.
- **Complete original resources** — the complete resource build bundles the original Windows icons, Segoe fonts, cursors, wallpapers, sounds, Start/taskbar artwork and Explorer assets. No resource import or setup is needed.

## Getting started

### Requirements

- macOS 14 Sonoma or later (tested on macOS 26 and 27).
- A Mac with Apple silicon (M1 or newer). Intel Macs are not supported in this preview.
- No Windows ISO, resource import, font installation or Homebrew is required to run the complete resource build.

### Installation

1. Download [WinShell-0.1.0-Local.dmg](https://github.com/mxhm11cr/WinShell/releases/download/v0.1.0/WinShell-0.1.0-Local.dmg), the complete resource build.
2. Open the DMG and drag **WinShell** to **Applications**.
3. Open WinShell. The preview is not notarized yet, so the first time macOS may say the developer cannot be verified: right-click WinShell → **Open** → **Open**.
4. Turn on **WinShell desktop**. The Windows desktop appears within a few seconds.

All original visual and audio resources are already inside the app. The `Local` filename identifies
the complete tested resource snapshot; it does not require a resource folder on the destination Mac.

When you turn WinShell on, macOS shows a notice that WinShell can run in the background — that is the item that starts WinShell after you sign in. WinShell does not ask for any other permission at startup. Location access is requested only when you open the Wi‑Fi list (macOS needs it to show network names), Bluetooth only when you open the Bluetooth list, and **Window control** (Accessibility) only if you turn it on in WinShell → Startup & desktop, so the taskbar can minimize and switch individual windows.

### Turning it off and uninstalling

- **Turn off:** open Start → Settings → **WinShell** and switch off **WinShell desktop**, or open the WinShell app. The Dock, menu bar, desktop icons and wallpaper come back exactly as they were.
- **Uninstall:** turn WinShell off, then run `~/Library/Application\ Support/WinShell/bin/winshell uninstall` and move WinShell to the Trash. If you move the app to the Trash while it is on, WinShell notices and restores macOS by itself.

WinShell installs no system extension, kernel extension, privileged helper or login hook. It writes only to your user account: its preferences, a per-user login item while it is on, and `~/Library/Application Support/WinShell` (backups, logs and imported resources).

## Screenshots

**Start and File Explorer**

![Start menu over File Explorer's This PC view](assets/screenshots/start-explorer.jpg)

**Settings and the WinShell control center**

![Settings showing WinShell > About](assets/screenshots/winshell-about.jpg)

**Personalization and Quick Settings**

![Personalization > Background with Quick Settings open](assets/screenshots/personalization-quick-settings.jpg)

**Choose a Windows 11 background**

![Personalization > Background with the Windows 11 wallpapers](assets/screenshots/personalization.jpg)

## Safety and recovery

Changing the desktop of a Mac must never leave it unusable. WinShell was built around complete reversibility:

- **Backed up before changed** — every macOS preference WinShell touches (Dock auto-hide, menu bar hiding, desktop icons, wallpaper) is backed up once before it is changed and recorded in a transaction log.
- **Idempotent on and off** — turning WinShell on twice or off twice is harmless; turning it off restores the original values, not Apple's defaults.
- **Crash watchdog** — if the shell stops responding or fails to start three times in a row, the standard macOS desktop is restored automatically.
- **Emergency shortcut** — **Ctrl + Option + Cmd + Esc** restores the normal macOS desktop instantly.
- **Standalone recovery script** — `bash ~/Library/Application\ Support/WinShell/emergency-restore.sh` works from any Terminal or SSH session, even if the WinShell app is damaged or deleted.
- **Nothing system-wide** — WinShell never modifies the sealed system volume, boot configuration, SIP, Gatekeeper or other security features, and never removes Apple's apps.

## How it works

WinShell runs as a regular user-level app on top of macOS' WindowServer. It draws its own taskbar, Start, flyouts and apps as native windows, follows running apps through public AppKit and Accessibility APIs, and talks to the hardware through Apple's frameworks (CoreWLAN, CoreAudio, IOKit, IOBluetooth). The macOS Dock, menu bar and desktop icons are hidden with reversible user preferences, not removed.

```text
macOS WindowServer and your Mac apps
        ↓
WinShell shell (taskbar · Start · tray · Quick Settings · Explorer · Settings)
        ↓
Session manager · backups · transaction log
        ↓
Watchdog (login item) · emergency restore
```

## Project structure

- `src/winshell/shell-core` — app lifecycle, session, flyouts, icon theme and the command channel.
- `src/winshell/taskbar`, `start-menu`, `search`, `system-tray`, `quick-settings` — the shell surfaces.
- `src/winshell/explorer` and `settings` — the File Explorer and Settings apps.
- `src/winshell/control` — the WinShell app (control center) and on/off handling.
- `src/winshell/native-bridge` and `compatibility` — Wi‑Fi, audio, power, Bluetooth, windows and version-aware private API wrappers.
- `scripts` — build, packaging, the `winshell` command line and the Windows resource importer.
- `recovery` and `watchdog` — the standalone emergency restore and the crash watchdog.

## FAQ

### Is this a Windows virtual machine?

No. WinShell runs no Windows code at all. It is a macOS app that recreates the Windows 11 desktop and controls your real Mac apps, so everything runs at native speed.

### Will I still see macOS?

After a restart you still sign in on the normal macOS login screen. Right after that WinShell starts and the Dock, menu bar and desktop icons stay hidden. Some macOS parts are still visible: app menus appear when you move the pointer to the top edge, and system dialogs, Mission Control and Spotlight keep their macOS look.

### How do I get back to the normal Mac desktop?

Switch off **WinShell desktop** in Settings → WinShell or in the WinShell app. In an emergency press **Ctrl + Option + Cmd + Esc**.

### Why does it ask for Location access?

macOS only reveals Wi‑Fi network names to apps with Location access. WinShell asks only when you open the Wi‑Fi list and never uses your location.

### Does it include Windows files?

The complete resource build includes the original Windows resource set inside the app and DMG. It works without importing resources, copying files or installing fonts. Original resources are credited to Microsoft and their respective rights holders; see [credits](docs/credits.md).

### macOS says the developer cannot be verified

The preview is not yet signed with an Apple Developer ID. Right-click WinShell → **Open** the first time. Download WinShell only from this repository's Releases page.

### Does it work on Intel Macs?

The build supports the host architecture by default. Set `WINSHELL_ARCH=universal` to build for Apple Silicon and Intel. Cross-compiled Intel execution still needs testing on an Intel Mac.

## Roadmap

- **Window management** — Snap Layouts and snap assist, Alt+Tab with live previews, a real Task View with virtual desktops.
- **Desktop** — desktop icons, Recycle Bin, right-click menu and widgets.
- **Notifications** — a Windows-style notification center and toasts.
- **Taskbar** — live window thumbnails, jump lists and more tray integration.
- **Explorer and Settings** — more pages, file operations and macOS settings mapped to their Windows counterparts.
- **Distribution** — Developer ID signing and notarization, automatic updates, universal (Intel) builds and more interface languages.

## Building from source

Requires Xcode with Swift 6 on macOS 14 or later.

```bash
bash scripts/build.sh          # build/WinShell.app
./scripts/winshell install     # install to ~/Applications (changes no settings)
./scripts/winshell enable      # turn the desktop on
./scripts/winshell status      # state, backups and watchdog
./scripts/winshell disable     # restore the macOS desktop
bash scripts/package.sh        # dist/WinShell-<version>-Local.dmg, .zip and checksums; all local assets
bash scripts/verify-package.sh # mount DMG, relocate app, verify resources with an empty state folder
python3 -m unittest discover -s tests -v
bash scripts/compare-visual-resources.sh # compare original vs bundled rendering in light/dark mode
```

Local builds automatically snapshot `~/Library/Application Support/WinShell/{WindowsAssets,Assets}`
and portable appearance defaults. An existing import is required on the build Mac only.
`WINSHELL_RESOURCE_SOURCE` optionally selects another state folder; no setting is required on the
destination Mac. Missing local resources stop the build instead of silently producing a different
interface. The real signed development app is kept in `~/Library/Caches/WinShell/Builds/` and linked
from `build/WinShell.app`, avoiding Desktop/iCloud metadata that invalidates app signatures. The DMG
and ZIP contain an ordinary complete app directory. `WINSHELL_BUILD_CACHE` can override the cache.

For the separate license-reviewed release workflow, use
`bash scripts/package.sh --profile redistributable`. CI explicitly uses that profile.

See [docs/engineering.md](docs/engineering.md) for the design and [docs/releasing.md](docs/releasing.md) for releases.

## Contributing, support and security

Bug reports, ideas and pull requests are all welcome — see [CONTRIBUTING.md](CONTRIBUTING.md). Use the [issue forms](https://github.com/mxhm11cr/WinShell/issues/new/choose) and [SUPPORT.md](SUPPORT.md) for problems, and report vulnerabilities privately as described in [SECURITY.md](SECURITY.md).

## License and attribution

Original WinShell code and documentation are licensed under [Apache-2.0](LICENSE), unless otherwise stated; see [NOTICE](NOTICE). All rights to bundled original Windows resources remain with Microsoft and their respective rights holders. Those resources are not relicensed under Apache-2.0. See [credits](docs/credits.md). Screenshots show apps and trademarks of their respective owners.

## Acknowledgments

WinShell is an independent, non-commercial project and is not affiliated with, endorsed by or sponsored by Microsoft or Apple. Original Windows icons, fonts, cursors, wallpapers, sounds and shell artwork are credited to Microsoft and their respective rights holders. Windows is a trademark of Microsoft Corporation. macOS and Finder are trademarks of Apple Inc.

## Star history

<a href="https://gitstars.io/repo/github/mxhm11cr/WinShell">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://gitstars.io/api/embed/gitstars.svg?provider=github&repo=mxhm11cr%2FWinShell&theme=dark&range=90d&metric=stars">
    <img alt="GitHub star history for mxhm11cr/WinShell" src="https://gitstars.io/api/embed/gitstars.svg?provider=github&repo=mxhm11cr%2FWinShell&theme=light&range=90d&metric=stars">
  </picture>
</a>
