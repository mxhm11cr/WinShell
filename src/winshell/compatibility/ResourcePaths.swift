import AppKit

/// All read-only resources travel with the app. User imports remain higher-priority
/// overrides; an incomplete override never hides a file shipped in the bundle.
enum ResourcePaths {
    static let support: URL = {
        if Bundle.main.bundleURL.pathExtension == "app", let url = Bundle.main.resourceURL { return url }
        // `swift run` / the unbundled executable: discover the checkout by structure,
        // rather than embedding a developer's source path in the executable.
        var url = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL.deletingLastPathComponent()
        for _ in 0..<9 {
            if FileManager.default.fileExists(atPath: url.appendingPathComponent("Package.swift").path),
               FileManager.default.fileExists(atPath: url.appendingPathComponent("scripts/winshell").path) { return url }
            url.deleteLastPathComponent()
        }
        return Bundle.main.resourceURL ?? Bundle.main.bundleURL
    }()

    static func roots(_ directory: String) -> [URL] {
        [Paths.state.appendingPathComponent(directory), support.appendingPathComponent(directory)]
    }

    static func file(_ relative: String, in directory: String) -> URL? {
        guard !relative.hasPrefix("/"), !relative.split(separator: "/").contains("..") else { return nil }
        return roots(directory).map { $0.appendingPathComponent(relative) }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }

    /// Merge directory listings by relative path, keeping user files first.
    static func files(_ relative: String, in directory: String, recursive: Bool = false) -> [URL] {
        var found: [String: URL] = [:]
        for root in roots(directory) {
            let base = root.appendingPathComponent(relative)
            let urls: [URL]
            if recursive {
                urls = FileManager.default.enumerator(at: base, includingPropertiesForKeys: [.isRegularFileKey])?
                    .compactMap { $0 as? URL } ?? []
            } else {
                urls = (try? FileManager.default.contentsOfDirectory(at: base, includingPropertiesForKeys: [.isRegularFileKey])) ?? []
            }
            for url in urls where (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
                let key = String(url.path.dropFirst(base.path.count + 1))
                if found[key] == nil { found[key] = url }
            }
        }
        return found.keys.sorted().compactMap { found[$0] }
    }

    static func registerDefaults() {
        guard let data = try? Data(contentsOf: support.appendingPathComponent("ResourceDefaults.plist")),
              let values = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any] else { return }
        // Registration defaults never replace the current installation's preferences.
        UserDefaults.standard.register(defaults: values)
    }

    static func portableWallpaper(_ path: String) -> String {
        for directory in ["WindowsAssets", "Assets"] {
            for root in roots(directory) where path.hasPrefix(root.path + "/") {
                return "winshell-resource:\(directory)/" + path.dropFirst(root.path.count + 1)
            }
        }
        return path
    }

    static func wallpaper(_ path: String) -> URL? {
        if path.hasPrefix("winshell-resource:") {
            let components = path.dropFirst("winshell-resource:".count).split(separator: "/", maxSplits: 1)
            guard components.count == 2, ["WindowsAssets", "Assets"].contains(String(components[0])) else { return nil }
            return file(String(components[1]), in: String(components[0]))
        }
        if FileManager.default.fileExists(atPath: path) { return URL(fileURLWithPath: path) }
        // Resolve preferences saved by older builds after moving the app or to another Mac.
        for directory in ["WindowsAssets", "Assets"] {
            if let range = path.range(of: "/\(directory)/") {
                return file(String(path[range.upperBound...]), in: directory)
            }
        }
        return nil
    }
}
