import AppKit
import IOBluetooth
import CoreBluetooth
import Carbon
import CoreWLAN

enum PageElement {
    case header(String)
    case card(SettingsCard)
    case view(NSView, CGFloat)
    case gap(CGFloat)
}

struct SettingsPage {
    let id: String, title: String, parent: String?
    let keywords: String
    let build: (SettingsWindowController) -> [PageElement]
}

/// Windows 11 (24H2) Settings structure.
enum SettingsPages {
    struct Category { let id: String, title: String }
    static var categories: [Category] { AppRole.isShell ? windowsCategories + [.init(id: "winshell", title: "WinShell")] : managerCategories }
    static let windowsCategories: [Category] = [
        .init(id: "home", title: "Home"), .init(id: "system", title: "System"),
        .init(id: "bluetooth", title: "Bluetooth & devices"), .init(id: "network", title: "Network & internet"),
        .init(id: "personalization", title: "Personalization"), .init(id: "apps", title: "Apps"),
        .init(id: "accounts", title: "Accounts"), .init(id: "time", title: "Time & language"),
        .init(id: "gaming", title: "Gaming"), .init(id: "accessibility", title: "Accessibility"),
        .init(id: "privacy", title: "Privacy & security"), .init(id: "update", title: "Windows Update"),
    ]

    static func page(_ id: String) -> SettingsPage? { all.first { $0.id == id } }
    static func category(of id: String) -> String {
        let ids = Set(categories.map(\.id))
        var cur = id
        while !ids.contains(cur), let p = page(cur)?.parent { cur = p }
        return cur
    }
    static func trail(_ id: String) -> [(String, String)] {
        var out: [(String, String)] = []
        var cur: String? = id
        while let c = cur, let p = page(c) { out.insert((p.title, p.id), at: 0); cur = p.parent }
        return out
    }
    static func search(_ q: String) -> [SettingsPage] {
        let q = q.lowercased().trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return [] }
        return all.filter { $0.title.lowercased().contains(q) || $0.keywords.lowercased().contains(q) }
            .sorted { ($0.title.lowercased().hasPrefix(q) ? 0 : 1) < ($1.title.lowercased().hasPrefix(q) ? 0 : 1) }
    }

    // MARK: helpers
    static func icon(_ name: String) -> NSImage? { WindowsAssets.icon("settings/\(name)") }
    static func nav(_ c: SettingsWindowController, _ glyph: UInt32, _ title: String, _ sub: String?, _ id: String) -> PageElement {
        .card(SettingsCard(glyph: glyph, title: title, subtitle: sub, chevron: 0xE76C) { [weak c] in c?.navigate(id) })
    }
    static func ext(_ glyph: UInt32, _ title: String, _ sub: String?, _ pane: String) -> PageElement {
        .card(SettingsCard(glyph: glyph, title: title, subtitle: sub, chevron: 0xE8A7, action: macPane(pane)))
    }
    static func info(_ glyph: UInt32?, _ title: String, _ value: String) -> PageElement {
        let l = makeLabel(value, 14, color: Fluent.secondary); l.alignment = .right
        l.frame.size = NSSize(width: min(420, (value as NSString).size(withAttributes: [.font: SFont.body]).width + 4), height: 20)
        return .card(SettingsCard(glyph: glyph, title: title, trailing: l))
    }
    static func toggle(_ glyph: UInt32?, _ title: String, _ sub: String?, _ on: Bool, _ set: @escaping (Bool) -> Void) -> PageElement {
        .card(SettingsCard(glyph: glyph, title: title, subtitle: sub, trailing: ToggleSwitch(on, onChange: set)))
    }
    static func combo(_ glyph: UInt32?, _ title: String, _ sub: String?, _ opts: [String], _ sel: Int, _ set: @escaping (Int) -> Void) -> PageElement {
        .card(SettingsCard(glyph: glyph, title: title, subtitle: sub, trailing: ComboBox(opts, selected: sel, onSelect: set)))
    }
    static func button(_ glyph: UInt32?, _ title: String, _ sub: String?, _ label: String, accent: Bool = false, _ act: @escaping () -> Void) -> PageElement {
        .card(SettingsCard(glyph: glyph, title: title, subtitle: sub, trailing: PushButton(label, accent: accent, action: act)))
    }

    static let d = UserDefaults.standard

    // MARK: Pages

    static let all: [SettingsPage] = windowsPages + managerPages
    static let windowsPages: [SettingsPage] = [
        // Home
        SettingsPage(id: "home", title: "Home", parent: nil, keywords: "overview") { c in
            var out: [PageElement] = [.view(DeviceHero(), 120)]
            out.append(.header("Recommended settings"))
            out.append(.card(SettingsCard(icon: icon("network"), title: "Wi-Fi", subtitle: WiFi.isOn ? (WiFi.ssid ?? (WiFi.isConnected ? "Connected" : "Not connected")) : "Off",
                                          trailing: ToggleSwitch(WiFi.isOn) { on in WiFi.setPower(on); DispatchQueue.main.asyncAfter(deadline: .now() + 1) { c.rerender() } })))
            out.append(.card(SettingsCard(icon: icon("bluetooth"), title: "Bluetooth & devices", subtitle: BT.summary, chevron: 0xE76C) { [weak c] in c?.navigate("bluetooth") }))
            out.append(.card(SettingsCard(icon: icon("personalization"), title: "Personalize your device", subtitle: "Background, colors, taskbar", chevron: 0xE76C) { [weak c] in c?.navigate("personalization") }))
            out.append(.card(SettingsCard(icon: icon("system"), title: "Display", subtitle: "Brightness, scale, resolution", chevron: 0xE76C) { [weak c] in c?.navigate("display") }))
            out.append(.card(SettingsCard(icon: icon("update"), title: "Windows Update", subtitle: "macOS \(ProcessInfo.processInfo.operatingSystemVersionString)", chevron: 0xE76C) { [weak c] in c?.navigate("update") }))
            return out
        },

        // System
        SettingsPage(id: "system", title: "System", parent: nil, keywords: "device pc") { c in
            [.view(DeviceHero(), 120),
             nav(c, 0xE7F4, "Display", "Monitors, brightness, night light, display profile", "display"),
             nav(c, 0xE767, "Sound", "Volume levels, output, input, sound devices", "sound"),
             ext(0xEA8F, "Notifications", "Alerts from apps and system, do not disturb", "com.apple.Notifications-Settings.extension"),
             ext(0xF5B0, "Focus", "Reduce distractions", "com.apple.Focus-Settings.extension"),
             nav(c, 0xE7E8, "Power & battery", "Sleep, battery usage, battery saver", "power"),
             nav(c, 0xEDA2, "Storage", "Storage space, drives, configuration rules", "storage"),
             nav(c, 0xE7C4, "Multitasking", "Snap windows, desktops, task switching", "multitasking"),
             nav(c, 0xE777, "Recovery", "Restore the standard macOS desktop, emergency shortcut", "recovery"),
             nav(c, 0xE946, "About", "Device specifications, rename PC, Windows specifications", "about")]
        },
        SettingsPage(id: "display", title: "Display", parent: "system", keywords: "brightness resolution scale monitor night light") { _ in
            let s = NSScreen.main
            let px = s.map { "\(Int($0.frame.width * $0.backingScaleFactor)) × \(Int($0.frame.height * $0.backingScaleFactor))" } ?? "—"
            var out: [PageElement] = [.header("Brightness & color")]
            if DisplayBrightness.isAvailable {
                let sl = SettingsSlider(value: DisplayBrightness.get() ?? 0.5) { DisplayBrightness.set($0) }
                out.append(.card(SettingsCard(glyph: 0xE706, title: "Brightness", subtitle: "Adjust the brightness of the built-in display", trailing: sl)))
            }
            out.append(ext(0xE708, "Night light", "Use warmer colors to help block blue light", "com.apple.Displays-Settings.extension"))
            out.append(.header("Scale & layout"))
            out.append(info(0xE740, "Scale", "\(Int((s?.backingScaleFactor ?? 1) * 100))%"))
            out.append(info(0xE7F4, "Display resolution", px))
            out.append(info(0xE7F4, "Display orientation", (s?.frame.width ?? 1) >= (s?.frame.height ?? 0) ? "Landscape" : "Portrait"))
            out.append(info(0xE7F4, "Displays", "\(NSScreen.screens.count)"))
            out.append(ext(0xE713, "Advanced display", "Display information, refresh rate", "com.apple.Displays-Settings.extension"))
            return out
        },
        SettingsPage(id: "sound", title: "Sound", parent: "system", keywords: "volume audio speaker mute output input microphone") { c in
            let outs = AudioDevices.all(output: true), ins = AudioDevices.all(output: false)
            let curOut = AudioDevices.defaultDevice(output: true), curIn = AudioDevices.defaultDevice(output: false)
            var out: [PageElement] = [.header("Output"),
                combo(0xE7F5, "Choose where to play sound", "Apps might use different settings", outs.map(\.name), outs.firstIndex { $0.id == curOut } ?? 0) { i in
                    if let d = outs[safe: i] { AudioDevices.setDefault(d.id, output: true); c.rerender() }
                },
                .card(SettingsCard(glyph: VolumeGlyph.current, title: "Volume", trailing: SettingsSlider(value: SystemAudio.volume) { SystemAudio.volume = $0 })),
                toggle(0xE74F, "Mute", nil, SystemAudio.muted) { SystemAudio.muted = $0; c.rerender() },
                .header("Input")]
            if !ins.isEmpty {
                out.append(combo(0xE720, "Choose a device for speaking or recording", "Apps might have their own settings", ins.map(\.name), ins.firstIndex { $0.id == curIn } ?? 0) { i in
                    if let d = ins[safe: i] { AudioDevices.setDefault(d.id, output: false); c.rerender() }
                })
                if let v = AudioDevices.inputVolume {
                    out.append(.card(SettingsCard(glyph: 0xE720, title: "Input volume", trailing: SettingsSlider(value: v) { AudioDevices.inputVolume = $0 })))
                }
            } else { out.append(info(0xE720, "Input", "No input devices found")) }
            out += [.header("Advanced"),
                    ext(0xE713, "More sound settings", "Alerts, sound effects", "com.apple.Sound-Settings.extension")]
            return out
        },
        SettingsPage(id: "wifi", title: "Wi-Fi", parent: "network", keywords: "wireless networks ssid connect password") { c in
            var out: [PageElement] = [
                .card(SettingsCard(glyph: 0xE701, title: "Wi-Fi", trailing: ToggleSwitch(WiFi.isOn) { on in WiFi.setPower(on); DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { c.rerender() } }))]
            guard WiFi.isOn else { return out }
            if let i = WiFi.iface, WiFi.isConnected {
                out.append(.header("\(WiFi.ssid ?? "Wi-Fi") properties"))
                let phy: [CWPHYMode: String] = [.mode11a: "802.11a", .mode11b: "802.11b", .mode11g: "802.11g", .mode11n: "Wi-Fi 4 (802.11n)", .mode11ac: "Wi-Fi 5 (802.11ac)", .mode11ax: "Wi-Fi 6 (802.11ax)"]
                let ch = i.wlanChannel()
                let band = ch.map { $0.channelBand == .band5GHz ? "5 GHz" : $0.channelBand == .band2GHz ? "2.4 GHz" : $0.channelBand == .band6GHz ? "6 GHz" : "—" } ?? "—"
                out += [info(nil, "SSID", WiFi.ssid ?? "Hidden (allow Location access to show)"),
                        info(nil, "Protocol", phy[i.activePHYMode()] ?? "—"),
                        info(nil, "Network band", band),
                        info(nil, "Network channel", ch.map { "\($0.channelNumber)" } ?? "—"),
                        info(nil, "Link speed (Transmit)", "\(Int(i.transmitRate())) Mbps"),
                        info(nil, "Signal", "\(i.rssiValue()) dBm"),
                        info(nil, "IPv4 address", Net.addresses().first { $0.0 == i.interfaceName }?.1 ?? "—"),
                        info(nil, "Physical address (MAC)", i.hardwareAddress()?.uppercased().replacingOccurrences(of: ":", with: "-") ?? "—")]
            }
            out.append(.header("Available networks"))
            if WiFiScan.networks.isEmpty && !WiFiScan.scanning {
                LocationAccess.shared.request { WiFiScan.scan { c.rerender() } }
                if LocationAccess.shared.granted { WiFiScan.scan { c.rerender() } }
            }
            if !LocationAccess.shared.granted && !LocationAccess.shared.undetermined {
                out.append(ext(0xE707, "Network names are hidden", "macOS shows Wi-Fi names only to apps with Location access", "com.apple.settings.PrivacySecurity.extension?Privacy_LocationServices"))
            }
            for n in WiFiScan.networks {
                let connected = n.ssid == WiFi.ssid
                let b = PushButton(connected ? "Disconnect" : "Connect", accent: !connected) {
                    if connected { WiFiScan.disconnect(); DispatchQueue.main.asyncAfter(deadline: .now() + 1) { c.rerender() }; return }
                    WiFiScan.connect(n, password: nil) { err in
                        guard err != nil else { c.rerender(); return }
                        guard n.secure else { c.rerender(); return }
                        let a = NSAlert(); a.messageText = "Connect to \(n.ssid)"; a.informativeText = "Enter the network security key"
                        let f = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24)); a.accessoryView = f
                        a.addButton(withTitle: "Next"); a.addButton(withTitle: "Cancel"); a.window.initialFirstResponder = f
                        guard a.runModal() == .alertFirstButtonReturn else { return }
                        WiFiScan.connect(n, password: f.stringValue) { err in
                            if let err { let e = NSAlert(); e.messageText = "Can't connect to this network"; e.informativeText = err; e.runModal() }
                            c.rerender()
                        }
                    }
                }
                out.append(.card(SettingsCard(icon: SignalIcon.image(bars: n.bars, secure: n.secure), title: n.ssid,
                                              subtitle: connected ? "Connected, \(n.security)" : n.security + (n.channel > 0 ? " · channel \(n.channel)" : ""), trailing: b)))
            }
            out.append(button(0xE72C, "Refresh", nil, "Scan again") { WiFiScan.scan { c.rerender() } })
            return out
        },
        SettingsPage(id: "power", title: "Power & battery", parent: "system", keywords: "battery sleep energy") { _ in
            let b = Battery.status()
            var out: [PageElement] = []
            if b.present {
                out.append(.view(BatteryHero(percent: b.percent, charging: b.charging), 96))
            }
            out += [.header("Power"),
                    ext(0xE7E8, "Screen and sleep", "Turn off screen and put the device to sleep", "com.apple.Lock-Screen-Settings.extension"),
                    ext(0xE945, "Energy mode", "Optimize power and performance", "com.apple.Battery-Settings.extension"),
                    button(0xE708, "Sleep", "Put this device to sleep now", "Sleep") { Session.sleep() }]
            return out
        },
        SettingsPage(id: "storage", title: "Storage", parent: "system", keywords: "disk drive space free") { _ in
            var out: [PageElement] = [.header("Devices and drives")]
            for v in KnownFolders.volumes {
                let vals = try? v.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey])
                let total = Int64(vals?.volumeTotalCapacity ?? 0), free = vals?.volumeAvailableCapacityForImportantUsage ?? 0
                out.append(.card(SettingsCard(icon: KnownFolders.icon(for: v), title: KnownFolders.driveName(for: v),
                                              subtitle: total > 0 ? "\(FileItem.humanSize(total - free)) used of \(FileItem.humanSize(total)) · \(FileItem.humanSize(free)) free" : nil,
                                              chevron: 0xE8A7) { ExplorerManager.shared.newWindow(.folder(v)) }))
            }
            out.append(ext(0xE74D, "Storage management", "Storage Sense, cleanup recommendations", "com.apple.settings.Storage"))
            return out
        },
        SettingsPage(id: "multitasking", title: "Multitasking", parent: "system", keywords: "snap desktops alt tab mission control") { _ in
            [ext(0xE7C4, "Desktops", "Task View and desktops use Mission Control", "com.apple.Desktop-Settings.extension"),
             info(0xE8A9, "Snap windows", "Coming in the WinShell window manager")]
        },
        SettingsPage(id: "recovery", title: "Recovery", parent: "system", keywords: "restore reset macos emergency winshell disable") { _ in
            [.header("Recovery options"),
             button(0xE777, "Restore the standard macOS desktop", "Turns WinShell off and restores every preference it changed", "Restore now", accent: true) {
                let a = NSAlert(); a.messageText = "Restore the standard macOS desktop?"
                a.informativeText = "WinShell will close and the Dock, desktop icons and menu bar come back. Turn it on again any time with “winshell enable”."
                a.addButton(withTitle: "Restore"); a.addButton(withTitle: "Cancel")
                if a.runModal() == .alertFirstButtonReturn { Session.emergencyRestore(reason: "settings") }
             },
             info(0xE765, "Emergency shortcut", "Ctrl + Option + Cmd + Esc"),
             info(0xE9D9, "Crash protection", "Restores macOS after 3 failed starts"),
             info(0xE8B7, "Recovery script", Paths.state.appendingPathComponent("emergency-restore.sh").path)]
        },
        SettingsPage(id: "about", title: "About", parent: "system", keywords: "specifications processor ram version build rename") { _ in
            let mem = ByteCountFormatter.string(fromByteCount: Int64(ProcessInfo.processInfo.physicalMemory), countStyle: .memory)
            let v = ProcessInfo.processInfo.operatingSystemVersion
            return [.view(DeviceHero(), 120),
                    .header("Device specifications"),
                    info(nil, "Device name", Host.current().localizedName ?? "—"),
                    info(nil, "Processor", SysInfo.cpu),
                    info(nil, "Installed RAM", mem),
                    info(nil, "Device model", SysInfo.model),
                    info(nil, "System type", "64-bit operating system, ARM-based processor"),
                    button(nil, "Rename this PC", nil, "Rename this PC", macPane("com.apple.Sharing-Settings.extension")),
                    .header("Windows specifications"),
                    info(nil, "Edition", "macOS with WinShell"),
                    info(nil, "Version", "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"),
                    info(nil, "OS build", SysInfo.build),
                    info(nil, "Shell", "WinShell (Windows 11 resources: build 26100)")]
        },

        // Bluetooth & devices
        SettingsPage(id: "bluetooth", title: "Bluetooth & devices", parent: nil, keywords: "bluetooth devices mouse keyboard headphones printer") { c in
            if !BT.authorized {
                return [.card(SettingsCard(icon: WindowsAssets.icon("settings/dev-bluetooth"), title: "Bluetooth",
                                           subtitle: BT.undetermined ? "Allow WinShell to show your Bluetooth devices" : "Bluetooth access is turned off for WinShell",
                                           trailing: PushButton(BT.undetermined ? "Allow access" : "Bluetooth settings") {
                                               if BT.undetermined { BT.requestAccess(); DispatchQueue.main.asyncAfter(deadline: .now() + 4) { c.rerender() } }
                                               else { openSettings("com.apple.BluetoothSettings") }
                                           })),
                        ext(0xE962, "Mouse", "Buttons, mouse pointer speed, scrolling", "com.apple.Mouse-Settings.extension"),
                        ext(0xE765, "Keyboard", "Key repeat, shortcuts", "com.apple.Keyboard-Settings.extension")]
            }
            var out: [PageElement] = [
                .card(SettingsCard(icon: WindowsAssets.icon("settings/dev-bluetooth"), title: "Bluetooth", subtitle: BT.isOn ? "Discoverable as “\(Host.current().localizedName ?? "this PC")”" : "Off",
                                   trailing: PushButton(BT.isOn ? "Bluetooth settings" : "Turn on", action: macPane("com.apple.BluetoothSettings")))),
            ]
            let devs = BT.devices
            if !devs.isEmpty {
                out.append(.header("Devices"))
                for dvc in devs {
                    out.append(.card(SettingsCard(icon: BT.icon(dvc), title: dvc.name ?? "Device", subtitle: dvc.isConnected() ? "Connected" : "Paired",
                                                  chevron: 0xE8A7, action: macPane("com.apple.BluetoothSettings"))))
                }
            }
            out += [.header("Device settings"),
                    ext(0xE962, "Mouse", "Buttons, mouse pointer speed, scrolling", "com.apple.Mouse-Settings.extension"),
                    ext(0xEFA5, "Touchpad", "Taps, gestures, scrolling, zooming", "com.apple.Trackpad-Settings.extension"),
                    ext(0xE765, "Keyboard", "Key repeat, shortcuts", "com.apple.Keyboard-Settings.extension"),
                    ext(0xE749, "Printers & scanners", "Preferences, troubleshoot", "com.apple.Print-Scan-Settings.extension")]
            return out
        },

        // Network & internet
        SettingsPage(id: "network", title: "Network & internet", parent: nil, keywords: "wifi wi-fi ethernet vpn proxy ip airplane") { c in
            var out: [PageElement] = [.view(NetworkHero(), 96),
                .card(SettingsCard(glyph: 0xE701, title: "Wi-Fi", subtitle: WiFi.isOn ? (WiFi.ssid ?? (WiFi.isConnected ? "Connected" : "Not connected")) : "Off",
                                   trailing: ToggleSwitch(WiFi.isOn) { on in WiFi.setPower(on); DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { c.rerender() } },
                                   chevron: 0xE76C) { [weak c] in c?.navigate("wifi") })]
            for (ifc, ip) in Net.addresses() { out.append(info(ifc.hasPrefix("en0") ? 0xE701 : 0xE839, ifc == "en0" ? "IPv4 address (Wi-Fi)" : "IPv4 address (\(ifc))", ip)) }
            out += [ext(0xE839, "Ethernet", "Authentication, IP and DNS settings", "com.apple.Network-Settings.extension"),
                    ext(0xE705, "VPN", "Add, connect, manage", "com.apple.NetworkExtensionSettingsUI.NESettingsUIExtension"),
                    ext(0xE774, "Proxy", "Proxy server for Wi-Fi and Ethernet connections", "com.apple.Network-Settings.extension"),
                    ext(0xE968, "Advanced network settings", "View all network adapters, network reset", "com.apple.Network-Settings.extension")]
            return out
        },

        // Personalization
        SettingsPage(id: "personalization", title: "Personalization", parent: nil, keywords: "theme wallpaper colors taskbar") { c in
            [.view(WallpaperPreview(), 180),
             nav(c, 0xEB9F, "Background", "Background image, color, slideshow", "background"),
             nav(c, 0xE790, "Colors", "Accent color, transparency effects, color theme", "colors"),
             nav(c, 0xE7F7, "Taskbar", "Taskbar behaviors, system pins", "taskbar"),
             nav(c, 0xE8FC, "Start", "Recent apps and items, folders", "start"),
             ext(0xE8D2, "Fonts", "Install, manage", "com.apple.FontBook")]
        },
        SettingsPage(id: "background", title: "Background", parent: "personalization", keywords: "wallpaper picture desktop") { c in
            [.view(WallpaperPreview(), 180), .header("Recent images"), .view(WallpaperGrid { c.rerender() }, WallpaperGrid.height),
             button(0xEB9F, "Choose a photo", nil, "Browse photos") {
                let p = NSOpenPanel(); p.allowedContentTypes = [.image]; p.directoryURL = KnownFolders.pinned[3].url
                if p.runModal() == .OK, let u = p.url { WinPrefs.wallpaper = u.path; c.rerender() }
             }]
        },
        SettingsPage(id: "colors", title: "Colors", parent: "personalization", keywords: "dark light mode accent theme") { c in
            [combo(0xE790, "Choose your mode", "Change the colors that appear in Windows and your apps", ["Light", "Dark"], Theme.isDark ? 1 : 0) { i in
                Appearance.setDark(i == 1)
             },
             .header("Accent color"),
             .view(AccentPicker { c.rerender() }, AccentPicker.height),
             ext(0xE81E, "Transparency effects", "Windows and surfaces appear translucent", "com.apple.Accessibility-Settings.extension")]
        },
        SettingsPage(id: "taskbar", title: "Taskbar", parent: "personalization", keywords: "alignment search task view pins") { _ in
            [.header("Taskbar items"),
             combo(0xE721, "Search", nil, ["Search box", "Hide"], WinPrefs.taskbarSearch ? 0 : 1) { WinPrefs.taskbarSearch = $0 == 0 },
             toggle(0xE7C4, "Task view", nil, WinPrefs.taskbarTaskView) { WinPrefs.taskbarTaskView = $0 },
             .header("Taskbar behaviors"),
             combo(0xE7F7, "Taskbar alignment", nil, ["Center", "Left"], WinPrefs.taskbarLeft ? 1 : 0) { WinPrefs.taskbarLeft = $0 == 1 }]
        },
        SettingsPage(id: "start", title: "Start", parent: "personalization", keywords: "recommended recent pinned") { _ in
            [toggle(0xE81C, "Show recently opened items in Start", nil, WinPrefs.startRecent) { WinPrefs.startRecent = $0 }]
        },

        // Apps
        SettingsPage(id: "apps", title: "Apps", parent: nil, keywords: "installed uninstall default startup") { c in
            [nav(c, 0xE71D, "Installed apps", "Uninstall and maintenance", "installed"),
             ext(0xE7AC, "Default apps", "Defaults for file and link types", "com.apple.Desktop-Settings.extension"),
             ext(0xE7B5, "Startup", "Apps that start automatically when you sign in", "com.apple.LoginItems-Settings.extension")]
        },
        SettingsPage(id: "installed", title: "Installed apps", parent: "apps", keywords: "uninstall programs") { c in
            AppCatalog.shared.apps.map { a in
                let bundle = Bundle(url: a.url)
                let ver = (bundle?.infoDictionary?["CFBundleShortVersionString"] as? String) ?? ""
                let system = a.url.path.hasPrefix("/System/")
                let more = FluentButton(glyph: 0xE712, tip: "More options")
                more.onClick = { b in
                    let m = NSMenu()
                    m.addItem(ClosureItem("Open") { TaskActions.launch(a.url) })
                    m.addItem(ClosureItem("Show in File Explorer") { ExplorerManager.shared.newWindow(.folder(a.url.deletingLastPathComponent())) })
                    let u = ClosureItem("Uninstall") { Apps.uninstall(a) { c.rerender() } }
                    u.isEnabled = !system; m.autoenablesItems = false; m.addItem(u)
                    themed(m).popUp(positioning: nil, at: NSPoint(x: 0, y: b.bounds.height), in: b)
                }
                return .card(SettingsCard(icon: a.icon, title: a.name, subtitle: [ver, system ? "Apple" : nil].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "  |  "), trailing: more))
            }
        },

        // Accounts
        SettingsPage(id: "accounts", title: "Accounts", parent: nil, keywords: "user sign in password family") { _ in
            [.view(AccountHero(), 110),
             .header("Account settings"),
             ext(0xE77B, "Your info", "Profile photo", "com.apple.Users-Groups-Settings.extension"),
             ext(0xE8D7, "Sign-in options", "Touch ID, password, security key", "com.apple.Touch-ID-Settings.extension"),
             ext(0xE716, "Other users", "Device access, work or school users", "com.apple.Users-Groups-Settings.extension")]
        },

        // Time & language
        SettingsPage(id: "time", title: "Time & language", parent: nil, keywords: "date clock time zone region language keyboard") { _ in
            let f = DateFormatter(); f.dateStyle = .full; f.timeStyle = .short
            let langs = Locale.preferredLanguages.prefix(4).map { Locale.current.localizedString(forIdentifier: $0) ?? $0 }
            return [.view(ClockHero(), 96),
                    info(0xEC92, "Date & time", f.string(from: Date())),
                    info(0xE909, "Time zone", TimeZone.current.localizedName(for: .standard, locale: .current) ?? TimeZone.current.identifier),
                    info(0xF2B7, "Windows display language", langs.first ?? "—"),
                    info(0xE774, "Country or region", Locale.current.region.flatMap { Locale.current.localizedString(forRegionCode: $0.identifier) } ?? "—"),
                    info(0xE765, "Keyboard layouts", Keyboards.names.joined(separator: ", ")),
                    ext(0xE787, "Date & time settings", "Set time automatically, time zone", "com.apple.Date-Time-Settings.extension"),
                    ext(0xF2B7, "Language & region", "Preferred languages, regional format", "com.apple.Localization-Settings.extension")]
        },

        // Gaming
        SettingsPage(id: "gaming", title: "Gaming", parent: nil, keywords: "game mode controller") { _ in
            [info(0xE7FC, "Game Mode", "Turns on automatically when a game runs full screen"),
             ext(0xE7FC, "Game controllers", "Configure controllers", "com.apple.Game-Controller-Settings.extension")]
        },

        // Accessibility
        SettingsPage(id: "accessibility", title: "Accessibility", parent: nil, keywords: "text size magnifier narrator voiceover contrast") { _ in
            [.header("Vision"),
             ext(0xE8E9, "Text size", "Text size throughout Windows and your apps", "com.apple.Accessibility-Settings.extension?Display"),
             ext(0xE81E, "Visual effects", "Scroll bars, transparency, animations", "com.apple.Accessibility-Settings.extension?Display"),
             ext(0xE8B0, "Mouse pointer and touch", "Mouse pointer color, size", "com.apple.Accessibility-Settings.extension?Display"),
             ext(0xE71E, "Magnifier", "Zoom", "com.apple.Accessibility-Settings.extension?Zoom"),
             ext(0xE790, "Color filters", "Colorblindness filters, grayscale, inverted", "com.apple.Accessibility-Settings.extension?Display"),
             ext(0xE7F4, "Narrator", "VoiceOver, voice, verbosity", "com.apple.Accessibility-Settings.extension?VoiceOver"),
             .header("Hearing"),
             ext(0xE767, "Audio", "Mono audio, audio notifications", "com.apple.Accessibility-Settings.extension?Audio"),
             ext(0xED1E, "Captions", "Styles", "com.apple.Accessibility-Settings.extension?Captions"),
             .header("Interaction"),
             ext(0xE720, "Speech", "Voice Control, dictation", "com.apple.Accessibility-Settings.extension?VoiceControl"),
             ext(0xE765, "Keyboard", "Sticky, Filter, and Toggle keys, on-screen keyboard", "com.apple.Accessibility-Settings.extension?Keyboard")]
        },

        // Privacy & security
        SettingsPage(id: "privacy", title: "Privacy & security", parent: nil, keywords: "location camera microphone permissions security sip gatekeeper filevault") { c in
            Security.refresh { c.rerender() }
            return [.header("Security"),
                    info(0xEA18, "System Integrity Protection", Security.sip),
                    info(0xE72E, "Gatekeeper (app & browser control)", Security.gatekeeper),
                    info(0xE8D7, "Device encryption (FileVault)", Security.fileVault),
                    ext(0xEA18, "Windows Security", "Antivirus, firewall and device protection", "com.apple.settings.PrivacySecurity.extension"),
                    .header("App permissions"),
                    ext(0xE707, "Location", nil, "com.apple.settings.PrivacySecurity.extension?Privacy_LocationServices"),
                    ext(0xE722, "Camera", nil, "com.apple.settings.PrivacySecurity.extension?Privacy_Camera"),
                    ext(0xE720, "Microphone", nil, "com.apple.settings.PrivacySecurity.extension?Privacy_Microphone"),
                    ext(0xE77B, "Contacts", nil, "com.apple.settings.PrivacySecurity.extension?Privacy_Contacts"),
                    ext(0xE787, "Calendar", nil, "com.apple.settings.PrivacySecurity.extension?Privacy_Calendars"),
                    ext(0xEB9F, "Pictures", nil, "com.apple.settings.PrivacySecurity.extension?Privacy_Photos"),
                    ext(0xE8B7, "File system", "Full Disk Access", "com.apple.settings.PrivacySecurity.extension?Privacy_AllFiles"),
                    ext(0xE7EF, "Accessibility", "Apps that control your computer", "com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility")]
        },

        // Windows Update
        SettingsPage(id: "update", title: "Windows Update", parent: nil, keywords: "update upgrade software version") { _ in
            let v = ProcessInfo.processInfo.operatingSystemVersion
            return [.view(UpdateHero(), 96),
                    button(0xE895, "macOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion) (\(SysInfo.build))", "Updates are delivered by Apple Software Update", "Check for updates", accent: true, macPane("com.apple.Software-Update-Settings.extension")),
                    .header("More options"),
                    ext(0xE81C, "Update history", nil, "com.apple.Software-Update-Settings.extension"),
                    ext(0xE713, "Advanced options", "Automatic updates, security responses", "com.apple.Software-Update-Settings.extension")]
        },
    ]
}

// MARK: - Data sources

enum WinPrefs {
    static let d = UserDefaults.standard
    static func changed() { NotificationCenter.default.post(name: .winShellModelChanged, object: nil); NotificationCenter.default.post(name: .winShellPrefsChanged, object: nil) }
    static var wallpaper: String? {
        get { d.string(forKey: "wallpaper").flatMap { ResourcePaths.wallpaper($0)?.path } }
        set { d.set(newValue.map { ResourcePaths.portableWallpaper($0) }, forKey: "wallpaper"); changed() }
    }
    static var taskbarLeft: Bool { get { d.string(forKey: "taskbarAlignment") == "left" } set { d.set(newValue ? "left" : "center", forKey: "taskbarAlignment"); changed() } }
    static var taskbarSearch: Bool { get { d.object(forKey: "taskbarSearch") as? Bool ?? true } set { d.set(newValue, forKey: "taskbarSearch"); changed() } }
    static var taskbarTaskView: Bool { get { d.object(forKey: "taskbarTaskView") as? Bool ?? true } set { d.set(newValue, forKey: "taskbarTaskView"); changed() } }
    static var startRecent: Bool { get { d.object(forKey: "startRecent") as? Bool ?? true } set { d.set(newValue, forKey: "startRecent"); changed() } }
    /// WinShell app options; all default to on.
    static func bool(_ key: String) -> Bool { d.object(forKey: key) as? Bool ?? true }
    static func set(_ key: String, _ v: Bool) { d.set(v, forKey: key); d.synchronize(); changed() }
    static var accentHex: String? { get { d.string(forKey: "accentColor") } set { d.set(newValue, forKey: "accentColor"); changed() } }
}
extension Notification.Name { static let winShellPrefsChanged = Notification.Name("WinShellPrefsChanged") }

enum SysInfo {
    static func sysctl(_ name: String) -> String {
        var size = 0; sysctlbyname(name, nil, &size, nil, 0)
        guard size > 0 else { return "—" }
        var buf = [CChar](repeating: 0, count: size); sysctlbyname(name, &buf, &size, nil, 0)
        return String(cString: buf)
    }
    static let cpu = sysctl("machdep.cpu.brand_string")
    static let model = sysctl("hw.model")
    static let build = sysctl("kern.osversion")
}

extension SystemAudio {
    static var deviceName: String {
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var a = AudioObjectPropertyAddress(mSelector: kAudioObjectPropertyName, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(device, &a, 0, nil, &size, &name) == noErr, let n = name?.takeRetainedValue() else { return "—" }
        return n as String
    }
}

enum BT {
    /// IOBluetooth blocks the calling thread while macOS shows its permission prompt, which
    /// would stall the shell (and trip the watchdog). Only touch it once access is granted.
    static var authorized: Bool { CBManager.authorization == .allowedAlways }
    static var undetermined: Bool { CBManager.authorization == .notDetermined }
    private static var requester: CBCentralManager?
    /// Shows the macOS Bluetooth permission prompt asynchronously.
    static func requestAccess() { requester = CBCentralManager(delegate: nil, queue: DispatchQueue.global()) }
    static var isOn: Bool { authorized && IOBluetoothHostController.default()?.powerState == kBluetoothHCIPowerStateON }
    static var devices: [IOBluetoothDevice] { authorized ? ((IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []) : [] }
    static var summary: String {
        guard authorized else { return "Bluetooth & devices" }
        guard isOn else { return "Bluetooth is off" }
        let n = devices.filter { $0.isConnected() }.count
        return n == 0 ? "Bluetooth is on" : "\(n) device\(n == 1 ? "" : "s") connected"
    }
    /// Device-class icons from the original Settings app.
    static func icon(_ d: IOBluetoothDevice) -> NSImage? {
        let major = d.deviceClassMajor, minor = d.deviceClassMinor
        let name: String
        switch major {
        case UInt32(kBluetoothDeviceClassMajorAudio): name = "dev-headphones"
        case UInt32(kBluetoothDeviceClassMajorPhone): name = "dev-phone"
        case UInt32(kBluetoothDeviceClassMajorPeripheral):
            name = (minor & 0x10) != 0 ? "dev-keyboard" : (minor & 0x20) != 0 ? "dev-mouse" : (minor & 0x02) != 0 ? "dev-gamepad" : "dev-mouse"
        default: name = "dev-bluetooth"
        }
        return WindowsAssets.icon("settings/\(name)")
    }
}

enum Net {
    static func addresses() -> [(String, String)] {
        var out: [(String, String)] = []
        var ifap: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifap) == 0, let first = ifap else { return [] }
        defer { freeifaddrs(ifap) }
        for p in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let ifa = p.pointee
            guard let sa = ifa.ifa_addr, sa.pointee.sa_family == UInt8(AF_INET) else { continue }
            let name = String(cString: ifa.ifa_name)
            guard name.hasPrefix("en") else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            getnameinfo(sa, socklen_t(sa.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST)
            out.append((name, String(cString: host)))
        }
        return out
    }
}

enum Keyboards {
    static var names: [String] {
        guard let list = TISCreateInputSourceList([kTISPropertyInputSourceCategory as String: kTISCategoryKeyboardInputSource as String,
                                                   kTISPropertyInputSourceIsSelectCapable as String: true] as CFDictionary, false)?.takeRetainedValue() as? [TISInputSource] else { return [] }
        return list.compactMap { s in
            guard let p = TISGetInputSourceProperty(s, kTISPropertyLocalizedName) else { return nil }
            return Unmanaged<CFString>.fromOpaque(p).takeUnretainedValue() as String
        }
    }
}

/// Read-only security status (never changed by WinShell).
enum Security {
    static var sip = "Checking…", gatekeeper = "Checking…", fileVault = "Checking…"
    private static var fetched = false
    static func refresh(_ done: @escaping () -> Void) {
        guard !fetched else { return }
        fetched = true
        DispatchQueue.global().async {
            func run(_ path: String, _ args: [String]) -> String {
                let p = Process(); p.executableURL = URL(fileURLWithPath: path); p.arguments = args
                let pipe = Pipe(); p.standardOutput = pipe; p.standardError = pipe
                try? p.run(); p.waitUntilExit()
                return String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            }
            let s = run("/usr/bin/csrutil", ["status"]).contains("enabled") ? "On" : "Off"
            let g = run("/usr/sbin/spctl", ["--status"]).contains("enabled") ? "On" : "Off"
            let f = run("/usr/bin/fdesetup", ["status"]).contains("On.") ? "On" : "Off"
            DispatchQueue.main.async { sip = s; gatekeeper = g; fileVault = f; done() }
        }
    }
}

enum Appearance {
    /// Light/Dark mode is a system setting; changed only when the user picks it here.
    static func setDark(_ dark: Bool) {
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-e", "tell application \"System Events\" to tell appearance preferences to set dark mode to \(dark)"]
        try? p.run()
    }
}

enum Apps {
    /// Windows "Uninstall" = move the app bundle to the Recycle Bin (recoverable).
    static func uninstall(_ a: AppEntry, done: @escaping () -> Void) {
        let alert = NSAlert(); alert.messageText = "Uninstall \(a.name)?"
        alert.informativeText = "This app will be moved to the Recycle Bin. You can restore it from there."
        alert.icon = a.icon
        alert.addButton(withTitle: "Uninstall"); alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        FileOps.recycle([a.url]) { AppCatalog.shared.scan(); done() }
    }
}

// MARK: - Hero cards

final class DeviceHero: NSView {
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        let img = WindowsAssets.icon("settings/dev-laptop")
        img?.draw(in: NSRect(x: 0, y: 12, width: 96, height: 96), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
        ((Host.current().localizedName ?? "This PC") as NSString).draw(at: NSPoint(x: 116, y: 34), withAttributes: [.font: SFont.subtitle, .foregroundColor: Fluent.text])
        (SysInfo.model as NSString).draw(at: NSPoint(x: 116, y: 66), withAttributes: [.font: SFont.caption, .foregroundColor: Fluent.secondary])
    }
}
final class NetworkHero: NSView {
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        Fluent.drawGlyph(WiFi.isOn ? 0xE701 : 0xEB55, in: NSRect(x: 0, y: 10, width: 72, height: 72), size: 56)
        let t = WiFi.isConnected ? (WiFi.ssid ?? "Wi-Fi") : "Not connected"
        (t as NSString).draw(at: NSPoint(x: 96, y: 22), withAttributes: [.font: SFont.subtitle, .foregroundColor: Fluent.text])
        ((WiFi.isConnected ? "Connected, secured" : "You're not connected to any networks") as NSString).draw(at: NSPoint(x: 96, y: 54), withAttributes: [.font: SFont.caption, .foregroundColor: Fluent.secondary])
    }
}
final class BatteryHero: NSView {
    let percent: Int, charging: Bool
    override var isFlipped: Bool { true }
    init(percent: Int, charging: Bool) { self.percent = percent; self.charging = charging; super.init(frame: .zero) }
    required init?(coder: NSCoder) { fatalError() }
    override func draw(_ dirtyRect: NSRect) {
        Fluent.drawGlyph(WindowsAssets.batteryGlyph(percent: percent, charging: charging), in: NSRect(x: 0, y: 8, width: 64, height: 72), size: 48)
        ("\(percent)%" as NSString).draw(at: NSPoint(x: 80, y: 16), withAttributes: [.font: Theme.font(28, .semibold), .foregroundColor: Fluent.text])
        ((charging ? "Charging" : "On battery") as NSString).draw(at: NSPoint(x: 80, y: 56), withAttributes: [.font: SFont.caption, .foregroundColor: Fluent.secondary])
    }
}
final class AccountHero: NSView {
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        let pic = NSRect(x: 0, y: 4, width: 96, height: 96)
        NSGraphicsContext.saveGraphicsState(); NSBezierPath(ovalIn: pic).addClip()
        Fluent.control.setFill(); pic.fill()
        WindowsAssets.icon("imageres/1029")?.draw(in: pic.insetBy(dx: 16, dy: 16), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        NSGraphicsContext.restoreGraphicsState()
        (NSFullUserName() as NSString).draw(at: NSPoint(x: 116, y: 24), withAttributes: [.font: SFont.subtitle, .foregroundColor: Fluent.text])
        ("Local Account · Administrator" as NSString).draw(at: NSPoint(x: 116, y: 56), withAttributes: [.font: SFont.caption, .foregroundColor: Fluent.secondary])
    }
}
final class ClockHero: NSView {
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        let f = DateFormatter(); f.timeStyle = .short
        (f.string(from: Date()) as NSString).draw(at: NSPoint(x: 0, y: 8), withAttributes: [.font: Theme.font(40, .semibold), .foregroundColor: Fluent.text])
        let g = DateFormatter(); g.dateStyle = .full
        (g.string(from: Date()) as NSString).draw(at: NSPoint(x: 2, y: 64), withAttributes: [.font: SFont.caption, .foregroundColor: Fluent.secondary])
    }
}
final class UpdateHero: NSView {
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        WindowsAssets.icon("settings/update")?.draw(in: NSRect(x: 0, y: 12, width: 64, height: 64), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
        ("Software updates" as NSString).draw(at: NSPoint(x: 84, y: 20), withAttributes: [.font: SFont.subtitle, .foregroundColor: Fluent.text])
        ("macOS updates are installed through Apple Software Update" as NSString).draw(at: NSPoint(x: 84, y: 52), withAttributes: [.font: SFont.caption, .foregroundColor: Fluent.secondary])
    }
}

/// Personalization preview: the current WinShell wallpaper inside a monitor-shaped frame.
final class WallpaperPreview: NSView {
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        let r = NSRect(x: 0, y: 4, width: 280, height: 170)
        let p = NSBezierPath(roundedRect: r, xRadius: 8, yRadius: 8)
        NSGraphicsContext.saveGraphicsState(); p.addClip()
        if let u = WindowsAssets.currentWallpaper(), let img = NSImage(contentsOf: u) {
            let s = img.size, k = max(r.width / s.width, r.height / s.height)
            img.draw(in: NSRect(x: r.midX - s.width * k / 2, y: r.midY - s.height * k / 2, width: s.width * k, height: s.height * k))
        }
        Theme.taskbarTint.setFill(); NSRect(x: r.minX, y: r.maxY - 14, width: r.width, height: 14).fill()
        NSGraphicsContext.restoreGraphicsState()
        Fluent.cardStroke.setStroke(); p.lineWidth = 2; p.stroke()
    }
}

/// Thumbnails of the original Windows 11 wallpapers.
final class WallpaperGrid: NSView {
    static let height: CGFloat = 2 * 104 + 8
    private let onChange: () -> Void
    private var cells: [(NSRect, URL)] = []
    override var isFlipped: Bool { true }
    init(onChange: @escaping () -> Void) { self.onChange = onChange; super.init(frame: .zero) }
    required init?(coder: NSCoder) { fatalError() }
    private static var thumbs: [URL: NSImage] = [:]
    override func mouseUp(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        if let hit = cells.first(where: { $0.0.contains(p) }) { WinPrefs.wallpaper = hit.1.path; onChange() }
    }
    override func draw(_ dirtyRect: NSRect) {
        cells = []
        let urls = WindowsAssets.wallpapers
        let cur = WindowsAssets.currentWallpaper()?.path
        for (i, u) in urls.prefix(12).enumerated() {
            let r = NSRect(x: CGFloat(i % 6) * 152, y: CGFloat(i / 6) * 104, width: 144, height: 96)
            cells.append((r, u))
            let img = WallpaperGrid.thumbs[u] ?? {
                guard let src = CGImageSourceCreateWithURL(u as CFURL, nil),
                      let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 320] as CFDictionary) else { return NSImage() }
                let i = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height)); WallpaperGrid.thumbs[u] = i; return i
            }()
            let p = NSBezierPath(roundedRect: r, xRadius: 4, yRadius: 4)
            NSGraphicsContext.saveGraphicsState(); p.addClip()
            let s = img.size, k = max(r.width / max(1, s.width), r.height / max(1, s.height))
            img.draw(in: NSRect(x: r.midX - s.width * k / 2, y: r.midY - s.height * k / 2, width: s.width * k, height: s.height * k))
            NSGraphicsContext.restoreGraphicsState()
            if u.path == cur { Theme.accent.setStroke(); let b = NSBezierPath(roundedRect: r.insetBy(dx: 1.5, dy: 1.5), xRadius: 4, yRadius: 4); b.lineWidth = 3; b.stroke() }
        }
    }
}

/// Windows accent color palette (the 48 swatches of Settings > Colors).
final class AccentPicker: NSView {
    static let palette: [UInt32] = [
        0xFFB900, 0xFF8C00, 0xF7630C, 0xCA5010, 0xDA3B01, 0xEF6950, 0xD13438, 0xFF4343,
        0xE74856, 0xE81123, 0xEA005E, 0xC30052, 0xE3008C, 0xBF0077, 0xC239B3, 0x9A0089,
        0x0078D4, 0x0063B1, 0x8E8CD8, 0x6B69D6, 0x8764B8, 0x744DA9, 0xB146C2, 0x881798,
        0x0099BC, 0x2D7D9A, 0x00B7C3, 0x038387, 0x00B294, 0x018574, 0x00CC6A, 0x10893E,
        0x7A7574, 0x5D5A58, 0x68768A, 0x515C6B, 0x567C73, 0x486860, 0x498205, 0x107C10,
        0x767676, 0x4C4A48, 0x69797E, 0x4A5459, 0x647C64, 0x525E54, 0x847545, 0x7E735F,
    ]
    static let height: CGFloat = 6 * 48 + 8
    private let onChange: () -> Void
    override var isFlipped: Bool { true }
    init(onChange: @escaping () -> Void) { self.onChange = onChange; super.init(frame: .zero) }
    required init?(coder: NSCoder) { fatalError() }
    private func rect(_ i: Int) -> NSRect { NSRect(x: CGFloat(i % 8) * 48, y: CGFloat(i / 8) * 48, width: 40, height: 40) }
    override func mouseUp(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        guard let i = AccentPicker.palette.indices.first(where: { rect($0).contains(p) }) else { return }
        WinPrefs.accentHex = String(format: "%06X", AccentPicker.palette[i]); onChange()
    }
    override func draw(_ dirtyRect: NSRect) {
        let cur = UInt32(WinPrefs.accentHex ?? "", radix: 16)
        for (i, c) in AccentPicker.palette.enumerated() {
            let r = rect(i)
            Fluent.color(c).setFill(); NSBezierPath(roundedRect: r, xRadius: 4, yRadius: 4).fill()
            if c == cur { Fluent.drawGlyph(0xE73E, in: r, size: 16, color: .white) }
        }
    }
}

/// Wi-Fi signal (+ lock) as an image for Settings cards.
enum SignalIcon {
    static func image(bars: Int, secure: Bool) -> NSImage {
        NSImage(size: NSSize(width: 20, height: 20), flipped: true) { r in
            SignalGlyph.draw(bars: bars, in: r, size: 16, color: Fluent.text)
            if secure { Fluent.drawGlyph(0xE72E, in: NSRect(x: 10, y: 10, width: 11, height: 11), size: 8, color: Fluent.text) }
            return true
        }
    }
}
