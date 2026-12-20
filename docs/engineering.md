# WinShell — engineering notes

Native Windows 11–style shell running on top of the real macOS WindowServer. Swift/AppKit,
no Electron/WebView, ~600 KB app, single process + one bash watchdog.

## Tested on
macOS 26–27 on Apple silicon (M1, 8 GB), with SIP and Gatekeeper enabled and left untouched.

## How suppression works (all user-level, all reversible)
| Component | Method | Verified |
|---|---|---|
| Dock | `com.apple.dock autohide=1`, `autohide-delay=1000` + restart Dock → no Dock window on screen | yes (CGWindowList shows no Dock window) |
| Finder desktop icons | `com.apple.finder CreateDesktop=0` + restart Finder | yes |
| Menu bar | `_HIHideMenuBar=1` + distributed notification `AppleInterfaceMenuBarHidingChangedNotification` (auto-hide; still reachable at top edge, which app menus need) | yes, applies live |
| Spotlight / Mission Control / Control Center UI | **not suppressed yet** | — |

Nothing touches the sealed system volume, boot config, SIP, AMFI or Gatekeeper. No privileged
helper. The only persistent item is a per-user LaunchAgent, which exists only while WinShell mode is on.

## Recovery design
- `scripts/winshell enable` backs up each key **once** (`present`+type+value, or `absent`) to
  `~/Library/Application Support/WinShell/backups/` before writing it; re-enabling never overwrites an
  original backup. Every change is appended to `transactions.log`.
- `recovery/emergency-restore.sh` is standalone (bash + defaults + launchctl only). It restores from
  backups; if a backup is missing for a key WinShell marked as modified, it resets to the Apple default.
  Ordered so the agent is removed **last** (it ignores SIGTERM so `bootout` can't cut it off mid-restore).
- `winshell disable` delegates to that same script, so the normal and emergency paths are one code path.
- Watchdog (`watchdog/winshell-watchdog.sh`, run by the LaunchAgent): relaunches the shell; counts a
  run < 60 s, or a stale heartbeat (> 30 s, or none within 20 s of launch) as a failure; 3 consecutive
  failures → automatic restore.
- Hotkey **Ctrl+Option+Cmd+Esc** → emergency restore (Carbon hotkey, needs no permissions).
- From any Terminal/SSH session: `bash ~/Library/Application\ Support/WinShell/emergency-restore.sh`

### Recovery tests
| Test | Result |
|---|---|
| enable → prefs changed, agent loaded, shell + heartbeat up | pass |
| disable → all 4 keys back to *absent*, agent unloaded, Dock/Finder restarted | pass |
| SIGKILL shell 3× → relaunched twice, then auto-restore | pass |
| SIGSTOP shell (hang) → killed after 31 s stale heartbeat, relaunched | pass |
| Emergency hotkey pressed physically | **not tested** (code path = same script) |

## Implemented shell components
- **Taskbar** (one per display, rebuilt on display changes): centered Start/Search/apps; pinned apps
  (persisted); live app lifecycle via NSWorkspace notifications + 1 s CGWindowList poll; grouped per
  app; idle/active indicator pills; click = launch / focus / minimize (AX) / reopen; context menu with
  the app's real windows (AX), pin/unpin, close, Force quit (⌥); overflow menu; tray; Show Desktop.
- **Windows 11 taskbar details**: Fluent Start glyph, pill search box, Task View (opens Mission
  Control), active-app hairline edge, "…" overflow, input-language indicator (shown when >1 layout),
  app row shifts left of center when crowded instead of overflowing early.
- **Icon theme** (`shell-core/IconTheme.swift`): original vector icons in the Windows 11 Fluent style for
  macOS system apps (Finder→folder, Safari→globe, Terminal, Settings gear, Mail, Calendar, Photos,
  Notes/TextEdit→notepad, Store, Calculator, Activity Monitor→task manager, Music, Messages, Maps…).
  Drawn in code, no Microsoft artwork. Third-party apps keep their own icons. Off switch:
  `defaults write com.winshell.shell windowsIcons -bool false`.
- **User asset overrides**: `winshell assets` creates `~/Library/Application Support/WinShell/Assets`
  (README inside). Icons/glyphs the user copies from their own licensed Windows replace the built-in
  drawings (by bundle id or role); Segoe UI Variable/Segoe UI is used automatically if installed.
  User overrides take precedence over bundled assets. Segoe UI Variable and Segoe Fluent Icons
  are process-registered from the imported or bundled resource set before any UI is created.
- **Start**: installed-app discovery (/Applications, /System/Applications, ~/Applications, …), pinned
  grid, All apps A–Z, Recommended (Spotlight `kMDItemLastUsedDate`), search (ranked apps + Spotlight
  files + settings/power actions, ↑/↓/Enter), user, power (sleep / shut down / restart / sign out via
  loginwindow, which shows its own confirmation; "Exit WinShell"). Ctrl+Esc toggles.
- **Quick Settings**: Wi-Fi power toggle (CoreWLAN), shortcut tiles, brightness (private
  DisplayServices, isolated in `compatibility/`, hidden if unavailable), volume (CoreAudio), battery (IOKit).
- **Calendar** flyout from the clock, locale-aware.

## Original Windows 11 resources
`winshell import [ISO | /Volumes/<install USB> | install.wim]` reads a Windows 11 installation source
read-only and writes atomically to `~/Library/Application Support/WinShell/WindowsAssets/` outside
the source tree. Failed extraction preserves the last working import. Default local builds bundle
the entire snapshot; the separate redistributable profile only includes reviewed assets.
Current import: Windows 11 Pro build 26100, 6,544 total resource files including overrides,
898.7 MiB logical size. `scripts/resources.py` records and verifies every file's hash and size.
`compatibility/ResourcePaths.swift` resolves user overrides first, then app-bundled files, merging
directory listings without hiding bundled resources when a partial local override exists.
Wallpaper preferences use a portable resource identifier; legacy absolute paths still resolve.
Bundled appearance defaults are registration defaults, preserving existing user choices.
- `scripts/peicons.py` rebuilds multi-size .ico groups from PE/.mun resources (2,654 groups: imageres,
  shell32, explorer, SystemSettings, Taskmgr, msedge, …). `scripts/embedded_images.py` carves PNG/SVG
  embedded in DLLs (Windows 11 logo from `basebrd.dll`, taskbar weather art from `Taskbar.View.dll`).
- Used at runtime (`compatibility/WindowsAssets.swift`): Segoe UI Variable with Small/Text/Display
  optical sizes + Segoe Fluent Icons (process-scoped registration, nothing installed system-wide);
  original app icons mapped to macOS counterparts (Finder→File Explorer, Safari→Edge, Terminal→cmd,
  System Settings→Settings, TextEdit/Notes→Notepad, Activity Monitor→Task Manager, Calculator, …);
  imageres file-type icons; img0/img19 wallpaper on a shell-owned desktop layer (macOS wallpaper setting
  untouched); Windows Logon sound once per session; Aero arrow cursor over shell surfaces.
- Investigated reuse of original components: Taskbar.View.dll / StartMenu.dll / StartDocked.dll are
  WinRT/XAML x64 PE binaries — they cannot execute on macOS, so behavior is reimplemented natively.
  The Start button is a Lottie AnimatedVisual compiled to native code (`AnimatedVisuals.StartLight/Dark`),
  not an image; WinShell uses the original logo geometry from branding with the Start gradient.
- This image omits inbox Store apps (Calculator/Photos/Terminal app packages) and Edge itself; apps with
  no Windows counterpart in the image keep their own original macOS icon (no home-made substitutes).
- System-wide cursor replacement has no public macOS API; Aero cursors apply to shell surfaces only.

## File Explorer (replaces Finder in the shell)
`src/winshell/Explorer/` — a native Windows 11 File Explorer running inside WinShell:
tabs (⌘/Ctrl+T, W, Ctrl+Tab), Back/Forward/Up/Refresh, breadcrumb address bar (click to type a path,
chevrons list subfolders), folder search (Spotlight, scoped), command bar (New, Cut, Copy, Paste,
Rename, Share, Delete, Sort, View, …), navigation pane (Home, pinned known folders, This PC with drive
letters C:, D:…, user folder), Home (Quick access + Recent), This PC (drives with capacity bars),
Details / Medium / Large icons views, inline rename (F2), drag & drop (same drive moves, other drive or
⌥ copies), status bar with view toggles, Windows 11 caption buttons and maximize-above-taskbar.
- Delete always goes to the Recycle Bin (macOS Trash); copies never overwrite ("name - Copy").
- The taskbar's File Explorer button, Start, and folder results open Explorer; Finder is not modified,
  it just appears on the taskbar only while it really has windows open.
- Windows app names are shown for the mapped macOS apps (Settings, Task Manager, Notepad, …).
- Calculator and Windows Terminal icons come from Microsoft's own open-source repositories
  (microsoft/calculator, microsoft/terminal), fetched by `winshell import`.

## Settings (replaces System Settings in the shell)
`src/winshell/Settings/` — native Windows 11 Settings: account card, "Find a setting" search,
the 12 categories with their original colored icons (carved from the Settings resource pack
`Windows.UI.SettingsAppThreshold.pri`, build 26100), breadcrumb titles, WinUI cards, toggles,
sliders, combo boxes and buttons.
- Live and changeable: Wi-Fi power, display brightness, volume and mute, wallpaper (original Windows
  wallpapers or a photo, on WinShell's desktop layer), accent color (48-swatch palette), light/dark mode
  (via System Events, only when picked), taskbar alignment, search box and Task View visibility,
  "Restore the standard macOS desktop" (System > Recovery), Uninstall (moves the app to the Recycle Bin).
- Live, read-only: device/CPU/RAM/model/build, battery, drives, IP addresses, audio output, paired
  Bluetooth devices (only after macOS Bluetooth permission is granted; IOBluetooth blocks the main
  thread while that prompt is open, so it is never called before), time zone, languages, keyboard
  layouts, SIP/Gatekeeper/FileVault status.
- Everything else opens the matching macOS pane (rows marked with the open-externally glyph).
- Taskbar, Start, Search and Quick Settings open WinShell Settings instead of System Settings.

## Start button
The taskbar Start logo uses the original Windows 11 logo geometry from `basebrd.dll` (both columns
of panes; an earlier version cropped only the left column) filled with the Start gradient. The real
taskbar button is a compiled Lottie animation (`AnimatedVisuals.StartLight/Dark`) with no image asset.

## Flyouts and Quick Settings (Windows 11 behavior)
- Start, Quick Settings and Calendar open with the Windows 11 slide-up (0.26 s, strong ease-out,
  clipped at the surface's bottom edge) and close by sliding down (0.15 s).
- Quick Settings: split Wi-Fi/Bluetooth tiles, Energy saver, Night light, Do not disturb,
  Accessibility; volume with mute and an output picker; battery footer with time remaining.
- Pages slide in like Windows: Wi-Fi (real CoreWLAN scan, signal bars + lock, connect with security
  key, disconnect; network names need macOS Location access), Bluetooth (paired devices),
  Sound output (CoreAudio devices; picking one sets the default output and system-sound output).
- Tray icons are Segoe Fluent glyphs (signal strength, volume level, battery) updated live from
  CoreWLAN events, CoreAudio property listeners and IOKit power notifications; scroll over them
  to change the volume. Settings has a Wi-Fi page (adapter properties + network list) and sound
  output/input device pickers with input volume.
- Test hooks: `winshell open quicksettings:wifi|sound|bluetooth|main`.

## Known limitations / not done yet
- **Other apps' window frames cannot be restyled** (title bar, traffic lights) through any public or
  private API from another process. It would need code injected into every app, which requires
  disabling SIP / library validation — not done, needs your explicit approval, and breaks across updates.
- **Accessibility permission** is required for minimize/restore of individual windows and the window
  list in the context menu. Without it the shell falls back to hide/unhide. The build is ad-hoc signed,
  so macOS may ask again after each rebuild.
- Window thumbnails need Screen Recording permission + ScreenCaptureKit — not implemented.
- Wi-Fi network name needs Location permission; Bluetooth toggling needs Bluetooth TCC — tile opens Settings.
- Not started: Desktop (icons/Recycle Bin), File Explorer, Window Manager (Snap Layouts, Alt+Tab, Task
  View, edge snapping), notifications, Spotlight/Mission Control/Control Center suppression.
- Maximized windows can extend under the taskbar (macOS `visibleFrame` doesn't know about it) —
  the window manager has to constrain them.
- Background-activity notice names "bash" because the agent runs the watchdog script; moving the
  watchdog into a signed helper inside the bundle would fix the label.
- The complete local build uses the original Segoe UI fonts, Fluent glyphs and Windows Start
  logo. The built-in drawings and system fonts remain fallbacks for the separate profile without
  Windows resources. Original creators and rights holders are acknowledged in credits.md.

## Layout
```
src/winshell/{shell-core,taskbar,start-menu,system-tray,quick-settings,search,native-bridge,compatibility,…}
recovery/emergency-restore.sh   watchdog/winshell-watchdog.sh   scripts/{winshell,build.sh}
resources/Info.plist            docs/
```
