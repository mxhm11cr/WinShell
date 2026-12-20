import AppKit
import CoreAudio
import CoreWLAN
import CoreLocation
import IOKit.ps
import AudioToolbox

extension Notification.Name {
    static let winShellAudioChanged = Notification.Name("WinShellAudioChanged")
    static let winShellPowerChanged = Notification.Name("WinShellPowerChanged")
    static let winShellNetworkChanged = Notification.Name("WinShellNetworkChanged")
}

// MARK: - Wi-Fi (CoreWLAN)

struct WiFiNetwork {
    let ssid: String
    let rssi: Int
    let secure: Bool
    let security: String
    let channel: Int
    let network: CWNetwork
    var bars: Int { WiFiScan.bars(rssi) }
}

/// Real Wi-Fi scanning and joining through CoreWLAN, as Windows' network list does.
/// macOS reveals network names to apps only with Location access, which is asked for the
/// first time the user opens the list.
enum WiFiScan {
    private(set) static var networks: [WiFiNetwork] = []
    private(set) static var scanning = false
    private(set) static var lastError: String?
    private static let queue = DispatchQueue(label: "winshell.wifi")
    private static var monitor: WiFiMonitor?

    static func bars(_ rssi: Int) -> Int { rssi == 0 ? 0 : rssi >= -55 ? 4 : rssi >= -67 ? 3 : rssi >= -75 ? 2 : 1 }
    static var currentBars: Int { WiFi.isOn ? bars(WiFi.iface?.rssiValue() ?? 0) : 0 }

    static func scan(_ done: @escaping () -> Void) {
        guard !scanning, let iface = WiFi.iface, WiFi.isOn else { done(); return }
        scanning = true
        queue.async {
            var found: [WiFiNetwork] = []
            var err: String?
            do {
                let set = try iface.scanForNetworks(withName: nil, includeHidden: false)
                var best: [String: WiFiNetwork] = [:]
                for n in set {
                    guard let ssid = n.ssid, !ssid.isEmpty else { continue }
                    let sec = securityName(n)
                    let w = WiFiNetwork(ssid: ssid, rssi: n.rssiValue, secure: sec != "Open", security: sec,
                                        channel: n.wlanChannel?.channelNumber ?? 0, network: n)
                    if let old = best[ssid], old.rssi >= w.rssi { continue }
                    best[ssid] = w
                }
                let cur = iface.ssid()
                found = best.values.sorted { a, b in
                    if (a.ssid == cur) != (b.ssid == cur) { return a.ssid == cur }
                    return a.rssi > b.rssi
                }
            } catch { err = error.localizedDescription }
            DispatchQueue.main.async { networks = found; lastError = err; scanning = false; done() }
        }
    }

    static func securityName(_ n: CWNetwork) -> String {
        if n.supportsSecurity(.wpa3Personal) || n.supportsSecurity(.wpa3Transition) { return "WPA3-Personal" }
        if n.supportsSecurity(.wpa2Personal) { return "WPA2-Personal" }
        if n.supportsSecurity(.wpaPersonal) || n.supportsSecurity(.wpaPersonalMixed) { return "WPA-Personal" }
        if n.supportsSecurity(.wpa3Enterprise) || n.supportsSecurity(.wpa2Enterprise) || n.supportsSecurity(.wpaEnterprise) { return "WPA2-Enterprise" }
        if n.supportsSecurity(.WEP) { return "WEP" }
        if n.supportsSecurity(.none) { return "Open" }
        return "Secured"
    }

    /// Joins a network. Saved networks connect with no password (macOS uses its keychain entry);
    /// otherwise the security key the user typed is used.
    static func connect(_ n: WiFiNetwork, password: String?, done: @escaping (String?) -> Void) {
        guard let iface = WiFi.iface else { done("No Wi-Fi adapter"); return }
        queue.async {
            var msg: String?
            do { try iface.associate(to: n.network, password: password) }
            catch { msg = (error as NSError).code == -3924 || (error as NSError).code == -3905 ? "The network security key isn't correct" : error.localizedDescription }
            DispatchQueue.main.async { done(msg); NotificationCenter.default.post(name: .winShellNetworkChanged, object: nil) }
        }
    }
    static func disconnect() {
        WiFi.iface?.disassociate()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { NotificationCenter.default.post(name: .winShellNetworkChanged, object: nil) }
    }

    /// CoreWLAN event delivery (power, SSID, link quality) → tray and Quick Settings refresh.
    static func startMonitoring() { if monitor == nil { monitor = WiFiMonitor() } }
}

final class WiFiMonitor: NSObject, CWEventDelegate {
    private let client = CWWiFiClient.shared()
    override init() {
        super.init()
        client.delegate = self
        for e in [CWEventType.powerDidChange, .ssidDidChange, .linkDidChange, .linkQualityDidChange] { try? client.startMonitoringEvent(with: e) }
    }
    private func changed() { DispatchQueue.main.async { NotificationCenter.default.post(name: .winShellNetworkChanged, object: nil) } }
    func powerStateDidChangeForWiFiInterface(withName interfaceName: String) { changed() }
    func ssidDidChangeForWiFiInterface(withName interfaceName: String) { changed() }
    func linkDidChangeForWiFiInterface(withName interfaceName: String) { changed() }
    func linkQualityDidChangeForWiFiInterface(withName interfaceName: String, rssi: Int, transmitRate: Double) { changed() }
}

/// Location access is what macOS requires before it reveals Wi-Fi network names.
final class LocationAccess: NSObject, CLLocationManagerDelegate {
    static let shared = LocationAccess()
    private let manager = CLLocationManager()
    private var waiters: [() -> Void] = []
    override init() { super.init(); manager.delegate = self }
    var status: CLAuthorizationStatus { manager.authorizationStatus }
    var granted: Bool { status == .authorizedAlways || status == .authorized }
    var undetermined: Bool { status == .notDetermined }
    func request(_ then: @escaping () -> Void) {
        guard undetermined else { then(); return }
        waiters.append(then)
        manager.requestWhenInUseAuthorization()
    }
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard !undetermined else { return }
        let w = waiters; waiters = []; w.forEach { $0() }
        NotificationCenter.default.post(name: .winShellNetworkChanged, object: nil)
    }
}

// MARK: - Audio devices (CoreAudio)

struct AudioDevice: Equatable {
    let id: AudioDeviceID
    let name: String
    let transport: UInt32
    /// Fluent glyph for the device type, as in Windows' sound output list.
    var glyph: UInt32 {
        switch transport {
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: return 0xE7F6 // headphones
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort: return 0xE7F4      // monitor
        case kAudioDeviceTransportTypeAirPlay: return 0xEC15
        case kAudioDeviceTransportTypeUSB: return 0xE88E
        default: return 0xE7F5                                                                       // speakers
        }
    }
}

enum AudioDevices {
    private static func addr(_ sel: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: sel, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
    private static let system = AudioObjectID(kAudioObjectSystemObject)

    static func all(output: Bool) -> [AudioDevice] {
        var a = addr(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &a, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &a, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.compactMap { id in
            var s = addr(kAudioDevicePropertyStreams, output ? kAudioDevicePropertyScopeOutput : kAudioDevicePropertyScopeInput)
            var n: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(id, &s, 0, nil, &n) == noErr, n > 0 else { return nil }
            var t = addr(kAudioDevicePropertyTransportType); var tr: UInt32 = 0; var ts = UInt32(4)
            AudioObjectGetPropertyData(id, &t, 0, nil, &ts, &tr)
            if tr == kAudioDeviceTransportTypeAggregate || tr == kAudioDeviceTransportTypeVirtual { return nil }
            var h = addr(kAudioDevicePropertyIsHidden); var hidden: UInt32 = 0; var hs = UInt32(4)
            if AudioObjectGetPropertyData(id, &h, 0, nil, &hs, &hidden) == noErr, hidden != 0 { return nil }
            return AudioDevice(id: id, name: name(id), transport: tr)
        }
    }
    static func name(_ id: AudioDeviceID) -> String {
        var a = addr(kAudioObjectPropertyName)
        var n: Unmanaged<CFString>?; var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &a, 0, nil, &size, &n) == noErr, let s = n?.takeRetainedValue() else { return "Audio device" }
        return s as String
    }
    static func defaultDevice(output: Bool) -> AudioDeviceID {
        var a = addr(output ? kAudioHardwarePropertyDefaultOutputDevice : kAudioHardwarePropertyDefaultInputDevice)
        var id = AudioDeviceID(0); var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        AudioObjectGetPropertyData(system, &a, 0, nil, &size, &id)
        return id
    }
    static func setDefault(_ id: AudioDeviceID, output: Bool) {
        var dev = id
        var a = addr(output ? kAudioHardwarePropertyDefaultOutputDevice : kAudioHardwarePropertyDefaultInputDevice)
        AudioObjectSetPropertyData(system, &a, 0, nil, UInt32(MemoryLayout<AudioDeviceID>.size), &dev)
        if output {   // system sounds follow the output, as on Windows
            var s = addr(kAudioHardwarePropertyDefaultSystemOutputDevice)
            AudioObjectSetPropertyData(system, &s, 0, nil, UInt32(MemoryLayout<AudioDeviceID>.size), &dev)
        }
    }
    /// Input (microphone) level of the default input device, if it has one.
    static var inputVolume: Float? {
        get {
            var a = addr(kAudioDevicePropertyVolumeScalar, kAudioDevicePropertyScopeInput)
            var v = Float32(0); var size = UInt32(4)
            return AudioObjectGetPropertyData(defaultDevice(output: false), &a, 0, nil, &size, &v) == noErr ? v : nil
        }
        set {
            guard var v = newValue else { return }
            var a = addr(kAudioDevicePropertyVolumeScalar, kAudioDevicePropertyScopeInput)
            AudioObjectSetPropertyData(defaultDevice(output: false), &a, 0, nil, 4, &v)
        }
    }

    // Change notifications: default device, device list, volume and mute of the current output.
    private static var watchedDevice: AudioDeviceID = 0
    private static let listener: AudioObjectPropertyListenerBlock = { _, _ in
        DispatchQueue.main.async { rewatch(); NotificationCenter.default.post(name: .winShellAudioChanged, object: nil) }
    }
    static func startMonitoring() {
        for sel in [kAudioHardwarePropertyDefaultOutputDevice, kAudioHardwarePropertyDefaultInputDevice, kAudioHardwarePropertyDevices] {
            var a = addr(sel); AudioObjectAddPropertyListenerBlock(system, &a, .main, listener)
        }
        rewatch()
    }
    private static func rewatch() {
        let d = defaultDevice(output: true)
        guard d != watchedDevice else { return }
        let sels = [kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyMute]
        if watchedDevice != 0 {
            for sel in sels { var a = addr(sel, kAudioDevicePropertyScopeOutput); AudioObjectRemovePropertyListenerBlock(watchedDevice, &a, .main, listener) }
        }
        watchedDevice = d
        for sel in sels { var a = addr(sel, kAudioDevicePropertyScopeOutput); AudioObjectAddPropertyListenerBlock(d, &a, .main, listener) }
    }
}

// MARK: - Power (IOKit power sources)

enum PowerMonitor {
    private static var source: CFRunLoopSource?
    static func start() {
        guard source == nil else { return }
        let cb: IOPowerSourceCallbackType = { _ in NotificationCenter.default.post(name: .winShellPowerChanged, object: nil) }
        guard let s = IOPSNotificationCreateRunLoopSource(cb, nil)?.takeRetainedValue() else { return }
        source = s
        CFRunLoopAddSource(CFRunLoopGetMain(), s, .defaultMode)
    }
    /// Windows wording: "2 hr 15 min remaining" / "3 hr 2 min until fully charged".
    static var timeText: String? {
        let b = Battery.status()
        guard b.present else { return nil }
        if b.charging {
            guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
                  let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
            for ps in list {
                if let d = IOPSGetPowerSourceDescription(blob, ps)?.takeUnretainedValue() as? [String: Any],
                   let m = d[kIOPSTimeToFullChargeKey] as? Int, m > 0 { return "\(fmt(m)) until fully charged" }
            }
            return nil
        }
        if b.onAC { return b.percent >= 99 ? "Fully charged" : "Plugged in, not charging" }
        let t = IOPSGetTimeRemainingEstimate()
        return t > 0 ? "\(fmt(Int(t / 60))) remaining" : nil
    }
    private static func fmt(_ min: Int) -> String { min >= 60 ? "\(min / 60) hr \(min % 60) min" : "\(min) min" }
}
