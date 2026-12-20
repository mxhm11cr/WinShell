import AppKit
import CoreAudio
import AudioToolbox
import CoreWLAN
import IOKit.ps

enum Battery {
    struct Status { var present: Bool; var percent: Int; var charging: Bool; var onAC: Bool }
    static func status() -> Status {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else {
            return Status(present: false, percent: 100, charging: false, onAC: true)
        }
        for ps in list {
            guard let d = IOPSGetPowerSourceDescription(blob, ps)?.takeUnretainedValue() as? [String: Any],
                  (d[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType else { continue }
            let cur = d[kIOPSCurrentCapacityKey] as? Int ?? 0, max = d[kIOPSMaxCapacityKey] as? Int ?? 100
            return Status(present: true, percent: max > 0 ? cur * 100 / max : 0,
                          charging: d[kIOPSIsChargingKey] as? Bool ?? false,
                          onAC: (d[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue)
        }
        return Status(present: false, percent: 100, charging: false, onAC: true)
    }
    static var symbol: String {
        let s = status()
        if !s.present { return "powerplug" }
        if s.charging || s.onAC { return "battery.100percent.bolt" }
        switch s.percent { case 88...: return "battery.100percent"; case 63...: return "battery.75percent"
        case 38...: return "battery.50percent"; case 13...: return "battery.25percent"; default: return "battery.0percent" }
    }
}

enum SystemAudio {
    private static func addr(_ sel: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: sel, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
    static var device: AudioDeviceID {
        var id = AudioDeviceID(0); var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var a = addr(kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &id)
        return id
    }
    static var volume: Float {
        get {
            var v = Float32(0); var size = UInt32(MemoryLayout<Float32>.size)
            var a = addr(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyScopeOutput)
            return AudioHardwareServiceGetPropertyData(device, &a, 0, nil, &size, &v) == noErr ? v : 0
        }
        set {
            var v = Float32(max(0, min(1, newValue)))
            var a = addr(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyScopeOutput)
            AudioHardwareServiceSetPropertyData(device, &a, 0, nil, UInt32(MemoryLayout<Float32>.size), &v)
            if v > 0 && muted { muted = false }
        }
    }
    static var muted: Bool {
        get {
            var m = UInt32(0); var size = UInt32(MemoryLayout<UInt32>.size)
            var a = addr(kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput)
            return AudioObjectGetPropertyData(device, &a, 0, nil, &size, &m) == noErr && m != 0
        }
        set {
            var m = UInt32(newValue ? 1 : 0)
            var a = addr(kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput)
            AudioObjectSetPropertyData(device, &a, 0, nil, UInt32(MemoryLayout<UInt32>.size), &m)
        }
    }
    static var symbol: String {
        if muted || volume == 0 { return "speaker.slash" }
        return volume < 0.33 ? "speaker.wave.1" : volume < 0.66 ? "speaker.wave.2" : "speaker.wave.3"
    }
}

enum WiFi {
    static var iface: CWInterface? { CWWiFiClient.shared().interface() }
    static var isOn: Bool { iface?.powerOn() ?? false }
    /// SSID requires Location permission on current macOS; RSSI does not.
    static var isConnected: Bool { (iface?.rssiValue() ?? 0) != 0 }
    static var ssid: String? { iface?.ssid() }
    static func setPower(_ on: Bool) {
        do { try iface?.setPower(on) } catch { Log.info("wifi setPower failed: \(error)") }
    }
    static var symbol: String { !isOn ? "wifi.slash" : isConnected ? "wifi" : "wifi.exclamationmark" }
}

func openSettings(_ pane: String) {
    if let u = URL(string: "x-apple.systempreferences:\(pane)") { NSWorkspace.shared.open(u) }
}
