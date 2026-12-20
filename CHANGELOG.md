# Changelog

## 0.1.0 — first public preview

- Windows 11-style desktop shell for macOS: taskbar, Start with slide-up animation, Search,
  system tray, Quick Settings, calendar flyout, File Explorer and a Settings app.
- Real system integration: CoreWLAN Wi-Fi scan/connect/disconnect, CoreAudio output and input
  device switching with live volume, IOKit battery status, Bluetooth device list.
- WinShell app (control center) to turn the desktop on/off and choose what is replaced.
- Seamless sign-in: WinShell starts before the macOS desktop is shown.
- Fully reversible: every changed preference is backed up and logged; crash watchdog with
  auto-restore, emergency shortcut Ctrl+Option+Cmd+Esc, standalone emergency-restore.sh.
- No permission prompts at startup; window control (Accessibility) is opt-in with an explanation.
- Complete local resource app/DMG/ZIP with original Windows icons, fonts, wallpapers, sounds,
  cursors, embedded shell artwork and themes; no destination-side import or resource setup.
- Per-file resource verification, portable wallpaper/defaults, relocatable bundle lookup and
  atomic build/import staging; signed outside synced Desktop folders.
- Packaged relocation checks, byte-identical light/dark resource rendering, actual macOS
  restoration verification and nine recovery/resource regression tests.
- Separate license-reviewed resource profile for CI; full draft assets are uploaded from the
  tested local snapshot and are never replaced by CI's resource-free validation build.
