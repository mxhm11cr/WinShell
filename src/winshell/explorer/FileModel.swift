import AppKit

/// What an Explorer tab shows.
enum Location: Equatable {
    case home
    case thisPC
    case folder(URL)
    case search(URL, String)

    var title: String {
        switch self {
        case .home: return "Home"
        case .thisPC: return "This PC"
        case .folder(let u): return KnownFolders.displayName(u)
        case .search(let u, let q): return "\(q) - Search Results in \(KnownFolders.displayName(u))"
        }
    }
    var folderURL: URL? {
        if case .folder(let u) = self { return u }
        if case .search(let u, _) = self { return u }
        return nil
    }
    var icon: NSImage? {
        switch self {
        case .home: return KnownFolders.homeIcon
        case .thisPC: return WindowsAssets.icon("imageres/109")
        case .folder(let u): return KnownFolders.icon(for: u)
        case .search: return WindowsAssets.icon("imageres/1025")
        }
    }
}

/// Windows known folders mapped onto the macOS home folders, with the original imageres icons.
enum KnownFolders {
    static let home = FileManager.default.homeDirectoryForCurrentUser
    struct Known { let name: String; let url: URL; let icon: String }
    static let pinned: [Known] = [
        Known(name: "Desktop", url: home.appendingPathComponent("Desktop"), icon: "imageres/183"),
        Known(name: "Downloads", url: home.appendingPathComponent("Downloads"), icon: "imageres/184"),
        Known(name: "Documents", url: home.appendingPathComponent("Documents"), icon: "imageres/112"),
        Known(name: "Pictures", url: home.appendingPathComponent("Pictures"), icon: "imageres/113"),
        Known(name: "Music", url: home.appendingPathComponent("Music"), icon: "imageres/108"),
        Known(name: "Videos", url: home.appendingPathComponent("Movies"), icon: "imageres/189"),
    ]
    static var homeIcon: NSImage? { WindowsAssets.glyph(0xE80F, size: 16, color: Fluent.text) }

    static func known(_ u: URL) -> Known? { pinned.first { $0.url.standardizedFileURL.path == u.standardizedFileURL.path } }

    static func displayName(_ u: URL) -> String {
        if let k = known(u) { return k.name }
        if u.path == "/" { return driveName(for: u) }
        if let v = try? u.resourceValues(forKeys: [.isVolumeKey]), v.isVolume == true { return driveName(for: u) }
        return FileManager.default.displayName(atPath: u.path)
    }

    static func icon(for u: URL) -> NSImage? {
        if let k = known(u) { return WindowsAssets.icon(k.icon) }
        if u.path == home.path { return WindowsAssets.icon("imageres/1029") }
        if u.path == "/" { return WindowsAssets.icon("imageres/36") }
        if let v = try? u.resourceValues(forKeys: [.isVolumeKey]), v.isVolume == true { return WindowsAssets.icon("imageres/32") }
        return WindowsAssets.icon("imageres/4")
    }

    /// Volumes in Windows drive-letter order: the startup disk is C:, then D:, E: …
    static var volumes: [URL] {
        let vols = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: [.volumeIsBrowsableKey], options: [.skipHiddenVolumes]) ?? []
        let root = URL(fileURLWithPath: "/")
        let others = vols.filter { $0.path != "/" && ((try? $0.resourceValues(forKeys: [.volumeIsBrowsableKey]).volumeIsBrowsable) ?? true) }
        return [root] + others.sorted { $0.path < $1.path }
    }
    static func driveLetter(for u: URL) -> String? {
        guard let i = volumes.firstIndex(where: { $0.path == u.path }) else { return nil }
        let letters = Array("CDEFGHIJKLMNOPQRSTUVWXYZ")
        return i < letters.count ? String(letters[i]) : nil
    }
    static func driveName(for u: URL) -> String {
        let name = u.path == "/" ? "Local Disk" : FileManager.default.displayName(atPath: u.path)
        return driveLetter(for: u).map { "\(name) (\($0):)" } ?? name
    }

    /// Breadcrumb segments for a folder, Windows style: known folders start at their own name,
    /// other paths start at the drive ("This PC > Local Disk (C:) > Users > …").
    static func breadcrumb(_ u: URL) -> [(String, Location)] {
        let path = u.standardizedFileURL.path
        for k in pinned where path == k.url.path || path.hasPrefix(k.url.path + "/") {
            var out: [(String, Location)] = [(k.name, .folder(k.url))]
            var cur = k.url
            for c in path.dropFirst(k.url.path.count).split(separator: "/") {
                cur = cur.appendingPathComponent(String(c)); out.append((String(c), .folder(cur)))
            }
            return out
        }
        let vol = volumes.filter { $0.path != "/" }.first { path == $0.path || path.hasPrefix($0.path + "/") } ?? URL(fileURLWithPath: "/")
        var out: [(String, Location)] = [("This PC", .thisPC), (driveName(for: vol), .folder(vol))]
        var cur = vol
        let rest = vol.path == "/" ? path : String(path.dropFirst(vol.path.count))
        for c in rest.split(separator: "/") { cur = cur.appendingPathComponent(String(c)); out.append((String(c), .folder(cur))) }
        return out
    }
}

struct FileItem {
    let url: URL
    let name: String
    let isDir: Bool
    let isApp: Bool
    let date: Date?
    let size: Int64?
    let kind: String

    static let keys: [URLResourceKey] = [.isDirectoryKey, .isPackageKey, .contentModificationDateKey, .fileSizeKey,
                                         .localizedTypeDescriptionKey, .isHiddenKey]
    init(url: URL) {
        self.url = url
        let v = try? url.resourceValues(forKeys: Set(FileItem.keys))
        let pkg = v?.isPackage ?? false
        isApp = url.pathExtension == "app"
        isDir = (v?.isDirectory ?? false) && !pkg
        name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: isApp ? "" : ".app")
        date = v?.contentModificationDate
        size = isDir || pkg ? nil : v?.fileSize.map(Int64.init)
        kind = isDir ? "File folder" : isApp ? "Application" : (v?.localizedTypeDescription ?? "File")
    }

    var icon: NSImage {
        if isApp { return IconTheme.icon(forAppAt: url) }
        if isDir { return KnownFolders.icon(for: url) ?? NSWorkspace.shared.icon(forFile: url.path) }
        return WindowsAssets.fileIcon(for: url) ?? NSWorkspace.shared.icon(forFile: url.path)
    }

    /// Details-view size column: Windows always shows whole KB ("1 KB" minimum).
    var sizeColumn: String {
        guard let s = size else { return "" }
        let kb = max(1, Int((Double(s) / 1024).rounded(.up)))
        return FileItem.grouping.string(from: NSNumber(value: kb)).map { "\($0) KB" } ?? "\(kb) KB"
    }
    static let grouping: NumberFormatter = { let f = NumberFormatter(); f.numberStyle = .decimal; return f }()
    static let dateFormat: DateFormatter = { let f = DateFormatter(); f.dateStyle = .short; f.timeStyle = .short; return f }()
    var dateColumn: String { date.map { FileItem.dateFormat.string(from: $0) } ?? "" }

    /// Status-bar size: "3.4 KB", "12.0 MB" (Windows uses 1024 units with these labels).
    static func humanSize(_ bytes: Int64) -> String {
        let units = ["bytes", "KB", "MB", "GB", "TB"]
        var v = Double(bytes), i = 0
        while v >= 1024 && i < units.count - 1 { v /= 1024; i += 1 }
        return i == 0 ? "\(bytes) bytes" : String(format: v < 10 ? "%.1f %@" : "%.0f %@", v, units[i])
    }
}

enum SortKey: String { case name, date, kind, size }

enum FileOps {
    static let fm = FileManager.default

    static func list(_ dir: URL, showHidden: Bool) throws -> [FileItem] {
        let opts: FileManager.DirectoryEnumerationOptions = showHidden ? [] : [.skipsHiddenFiles]
        return try fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: FileItem.keys, options: opts).map(FileItem.init)
    }

    static func sort(_ items: [FileItem], by key: SortKey, ascending: Bool) -> [FileItem] {
        items.sorted { a, b in
            if a.isDir != b.isDir { return a.isDir } // folders first, as in Explorer
            let r: ComparisonResult
            switch key {
            case .name: r = a.name.localizedStandardCompare(b.name)
            case .date: r = (a.date ?? .distantPast) < (b.date ?? .distantPast) ? .orderedAscending : (a.date == b.date ? a.name.localizedStandardCompare(b.name) : .orderedDescending)
            case .kind: r = a.kind == b.kind ? a.name.localizedStandardCompare(b.name) : a.kind.localizedStandardCompare(b.kind)
            case .size: r = (a.size ?? -1) == (b.size ?? -1) ? a.name.localizedStandardCompare(b.name) : ((a.size ?? -1) < (b.size ?? -1) ? .orderedAscending : .orderedDescending)
            }
            return ascending ? r == .orderedAscending : r == .orderedDescending
        }
    }

    /// "New folder", "New folder (2)" …
    static func uniqueNew(in dir: URL, base: String, ext: String = "") -> URL {
        var n = 1
        while true {
            let name = (n == 1 ? base : "\(base) (\(n))") + (ext.isEmpty ? "" : ".\(ext)")
            let u = dir.appendingPathComponent(name)
            if !fm.fileExists(atPath: u.path) { return u }
            n += 1
        }
    }
    /// Windows copy naming: "name - Copy.ext", "name - Copy (2).ext"
    static func uniqueCopy(of src: URL, in dir: URL) -> URL {
        let target = dir.appendingPathComponent(src.lastPathComponent)
        if !fm.fileExists(atPath: target.path) { return target }
        let ext = src.pathExtension, base = src.deletingPathExtension().lastPathComponent
        return uniqueNew(in: dir, base: "\(base) - Copy", ext: ext)
    }

    /// Copy or move on a background queue; never overwrites (conflicts get " - Copy" names).
    static func transfer(_ urls: [URL], to dir: URL, move: Bool, done: @escaping ([String]) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            var errors: [String] = []
            for u in urls {
                let src = u.standardizedFileURL
                if dir.standardizedFileURL.path == src.path || dir.standardizedFileURL.path.hasPrefix(src.path + "/") {
                    errors.append("“\(src.lastPathComponent)”: the destination folder is a subfolder of the source folder."); continue
                }
                if move && src.deletingLastPathComponent().path == dir.standardizedFileURL.path { continue }
                let dest = uniqueCopy(of: src, in: dir)
                do {
                    if move { try fm.moveItem(at: src, to: dest) } else { try fm.copyItem(at: src, to: dest) }
                } catch { errors.append("“\(src.lastPathComponent)”: \(error.localizedDescription)") }
            }
            DispatchQueue.main.async { done(errors) }
        }
    }

    /// Delete = move to the Recycle Bin (macOS Trash). Nothing is ever permanently deleted.
    static func recycle(_ urls: [URL], done: @escaping () -> Void) {
        guard !urls.isEmpty else { return }
        NSWorkspace.shared.recycle(urls) { _, err in
            if let err { DispatchQueue.main.async { showError("Couldn't move to the Recycle Bin", err.localizedDescription) } }
            DispatchQueue.main.async { done() }
        }
    }

    static func rename(_ u: URL, to newName: String) -> URL? {
        let name = newName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, name != u.lastPathComponent else { return nil }
        if name.contains("/") || name.contains(":") {
            showError("Rename", "A file name can't contain any of the following characters: / :"); return nil
        }
        let dest = u.deletingLastPathComponent().appendingPathComponent(name)
        if fm.fileExists(atPath: dest.path) && dest.path.lowercased() != u.path.lowercased() {
            showError("Rename", "There is already a file with the same name in this location."); return nil
        }
        do { try fm.moveItem(at: u, to: dest); return dest } catch { showError("Rename", error.localizedDescription); return nil }
    }

    static func showError(_ title: String, _ text: String) {
        let a = NSAlert(); a.messageText = title; a.informativeText = text; a.alertStyle = .warning
        a.runModal()
    }
}

/// Watches one directory and calls back (debounced) when its entries change.
final class FolderWatcher {
    private var source: DispatchSourceFileSystemObject?
    private var pending: DispatchWorkItem?
    func watch(_ url: URL?, onChange: @escaping () -> Void) {
        source?.cancel(); source = nil
        guard let url else { return }
        let fd = open(url.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let s = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .delete], queue: .main)
        s.setEventHandler { [weak self] in
            self?.pending?.cancel()
            let w = DispatchWorkItem(block: onChange); self?.pending = w
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: w)
        }
        s.setCancelHandler { close(fd) }
        s.resume(); source = s
    }
    deinit { source?.cancel() }
}

/// Spotlight search inside one folder (Explorer's search box).
final class FolderSearch: NSObject {
    private let q = NSMetadataQuery()
    private var completion: (([URL]) -> Void)?
    func run(in dir: URL, text: String, completion: @escaping ([URL]) -> Void) {
        self.completion = completion
        q.predicate = NSPredicate(format: "kMDItemFSName LIKE[cd] %@", "*\(text)*")
        q.searchScopes = [dir]
        NotificationCenter.default.addObserver(self, selector: #selector(done), name: .NSMetadataQueryDidFinishGathering, object: q)
        q.start()
    }
    func cancel() { q.stop(); completion = nil }
    @objc private func done() {
        q.disableUpdates()
        var out: [URL] = []
        for i in 0..<min(q.resultCount, 500) {
            if let it = q.result(at: i) as? NSMetadataItem, let p = it.value(forAttribute: NSMetadataItemPathKey) as? String { out.append(URL(fileURLWithPath: p)) }
        }
        q.stop(); completion?(out); completion = nil
    }
}
