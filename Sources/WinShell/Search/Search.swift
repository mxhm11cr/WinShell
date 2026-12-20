import AppKit

struct AppEntry {
    let url: URL
    let name: String
    var icon: NSImage { IconTheme.icon(forAppAt: url) }
}

/// Installed-application discovery (the folders LaunchServices registers apps from).
final class AppCatalog {
    static let shared = AppCatalog()
    private(set) var apps: [AppEntry] = []
    private var scannedAt = Date.distantPast

    private let roots = ["/Applications", "/System/Applications", "/System/Applications/Utilities",
                         "/Applications/Utilities", NSHomeDirectory() + "/Applications",
                         "/System/Library/CoreServices/Finder.app"]

    func refreshIfStale() { if Date().timeIntervalSince(scannedAt) > 60 { scan() } }

    func scan() {
        var seen = Set<String>(), out: [AppEntry] = []
        let fm = FileManager.default
        func add(_ u: URL) {
            let p = u.resolvingSymlinksInPath().path
            guard !seen.contains(p) else { return }
            seen.insert(p)
            let name = WindowsAssets.displayName(Bundle(path: p)?.bundleIdentifier) ?? fm.displayName(atPath: p).replacingOccurrences(of: ".app", with: "")
            out.append(AppEntry(url: URL(fileURLWithPath: p), name: name))
        }
        for root in roots {
            let ru = URL(fileURLWithPath: root)
            if ru.pathExtension == "app" { if fm.fileExists(atPath: root) { add(ru) }; continue }
            guard let e = fm.enumerator(at: ru, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { continue }
            for case let u as URL in e {
                if e.level > 2 { e.skipDescendants(); continue }
                if u.pathExtension == "app" { add(u) }
            }
        }
        apps = out.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        scannedAt = Date()
    }

    /// Ranked: exact/prefix of name, then prefix of any word, then substring.
    func search(_ q: String) -> [AppEntry] {
        let q = q.lowercased()
        func score(_ a: AppEntry) -> Int? {
            let n = a.name.lowercased()
            if n == q { return 0 }
            if n.hasPrefix(q) { return 1 }
            if n.split(whereSeparator: { $0 == " " || $0 == "-" }).contains(where: { $0.hasPrefix(q) }) { return 2 }
            if n.contains(q) { return 3 }
            return nil
        }
        return apps.compactMap { a in score(a).map { (a, $0) } }.sorted { $0.1 < $1.1 }.map(\.0)
    }
}

/// Spotlight-backed file search and recent-files queries (NSMetadataQuery = the macOS index).
final class SpotlightQuery: NSObject {
    private let q = NSMetadataQuery()
    private var completion: (([URL]) -> Void)?
    private let limit: Int

    init(predicate: NSPredicate, sortByLastUsed: Bool, limit: Int) {
        self.limit = limit
        super.init()
        q.predicate = predicate
        q.searchScopes = [NSMetadataQueryUserHomeScope]
        if sortByLastUsed { q.sortDescriptors = [NSSortDescriptor(key: NSMetadataItemLastUsedDateKey, ascending: false)] }
        NotificationCenter.default.addObserver(self, selector: #selector(done), name: .NSMetadataQueryDidFinishGathering, object: q)
    }
    func run(_ completion: @escaping ([URL]) -> Void) {
        self.completion = completion
        q.start()
    }
    func cancel() { q.stop(); completion = nil }
    @objc private func done() {
        q.disableUpdates()
        var urls: [URL] = []
        for i in 0..<q.resultCount {
            guard let item = q.result(at: i) as? NSMetadataItem,
                  let path = item.value(forAttribute: NSMetadataItemPathKey) as? String else { continue }
            if path.contains("/Library/") || path.contains("/.") || path.hasSuffix(".app") { continue }
            urls.append(URL(fileURLWithPath: path))
            if urls.count >= limit { break }
        }
        q.stop()
        completion?(urls); completion = nil
    }

    static func recent(limit: Int = 6) -> SpotlightQuery {
        let since = Date().addingTimeInterval(-45 * 86400) as NSDate
        return SpotlightQuery(predicate: NSPredicate(format: "kMDItemLastUsedDate >= %@ AND kMDItemContentTypeTree != 'public.folder'", since),
                              sortByLastUsed: true, limit: limit)
    }
    static func files(matching text: String, limit: Int = 8) -> SpotlightQuery {
        SpotlightQuery(predicate: NSPredicate(format: "kMDItemDisplayName LIKE[cd] %@", "*\(text)*"), sortByLastUsed: true, limit: limit)
    }
}

/// System actions reachable from search, like Windows Search's "Settings" results.
struct SystemAction {
    let title: String, symbol: String, run: () -> Void
    static let all: [SystemAction] = [
        .init(title: "Settings", symbol: "gearshape") { SettingsManager.shared.open() },
        .init(title: "Wi-Fi settings", symbol: "wifi") { SettingsManager.shared.open("network") },
        .init(title: "Bluetooth settings", symbol: "dot.radiowaves.left.and.right") { SettingsManager.shared.open("bluetooth") },
        .init(title: "Display settings", symbol: "display") { SettingsManager.shared.open("display") },
        .init(title: "Sound settings", symbol: "speaker.wave.2") { SettingsManager.shared.open("sound") },
        .init(title: "Battery settings", symbol: "battery.75percent") { SettingsManager.shared.open("power") },
        .init(title: "Sleep", symbol: "moon") { Session.sleep() },
        .init(title: "Restart", symbol: "arrow.clockwise") { Session.restart() },
        .init(title: "Shut down", symbol: "power") { Session.shutdown() },
        .init(title: "Sign out", symbol: "rectangle.portrait.and.arrow.right") { Session.logout() },
        .init(title: "Exit WinShell (restore macOS desktop)", symbol: "arrow.uturn.backward") { Session.disable() },
    ]
    static func search(_ q: String) -> [SystemAction] {
        let q = q.lowercased()
        return all.filter { $0.title.lowercased().contains(q) }
    }
}
