import AppKit

/// WinShell's own File Explorer — the Windows 11 file manager, implemented natively. It takes
/// Finder's place in the taskbar, Start and folder opening; Finder itself is left untouched.
final class ExplorerManager {
    static let shared = ExplorerManager()
    private(set) var windows: [ExplorerWindowController] = []

    var hasWindows: Bool { !windows.isEmpty }
    var isActive: Bool { NSApp.isActive && windows.contains { $0.window.isKeyWindow || $0.window.isMainWindow } }
    var allMinimized: Bool { windows.allSatisfy { $0.window.isMiniaturized } }

    @discardableResult
    func newWindow(_ loc: Location = .home) -> ExplorerWindowController {
        ShellMenu.install()
        let c = ExplorerWindowController(loc)
        windows.append(c)
        c.show(cascadeFrom: windows.dropLast().last?.window)
        changed()
        return c
    }
    func open(folder url: URL) { newWindow(.folder(url)) }

    /// Taskbar click, Windows semantics: no window → open one; active → minimize all;
    /// otherwise restore and bring all Explorer windows forward.
    func taskbarClick() {
        if windows.isEmpty { newWindow(); return }
        if isActive && !allMinimized { windows.forEach { $0.window.miniaturize(nil) }; return }
        NSApp.activate(ignoringOtherApps: true)
        for c in windows { if c.window.isMiniaturized { c.window.deminiaturize(nil) }; c.window.orderFront(nil) }
        windows.last?.window.makeKeyAndOrderFront(nil)
    }
    func closed(_ c: ExplorerWindowController) { windows.removeAll { $0 === c }; changed() }
    func changed() { NotificationCenter.default.post(name: .winShellModelChanged, object: nil) }
}

/// Routes "open this" from shell surfaces: folders go to File Explorer, everything else to
/// its default macOS app.
enum ShellOpen {
    static func open(_ url: URL) {
        let v = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
        if v?.isDirectory == true && v?.isPackage != true && WinPrefs.bool("replaceFinder") { ExplorerManager.shared.open(folder: url); return }
        if url.pathExtension == "app" { TaskActions.launch(url); return }
        NSWorkspace.shared.open(url)
    }
    static let finderPath = "/System/Library/CoreServices/Finder.app"
    static func isFinder(_ url: URL?) -> Bool { url?.standardizedFileURL.path == finderPath && WinPrefs.bool("replaceFinder") }
}

/// Hidden main menu so standard editing shortcuts (⌘C/⌘V/⌘A/⌘Z) reach text fields and
/// the file views in WinShell's own windows. The menu bar itself stays hidden.
enum ShellMenu {
    static func install() {
        guard NSApp.mainMenu == nil || NSApp.mainMenu?.item(withTitle: "Edit") == nil else { return }
        let main = NSApp.mainMenu ?? NSMenu()
        let appItem = NSMenuItem(); appItem.submenu = NSMenu(); main.addItem(appItem)
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let ei = NSMenuItem(title: "Edit", action: nil, keyEquivalent: ""); ei.submenu = edit; main.addItem(ei)
        NSApp.mainMenu = main
    }
}

final class ExplorerWindow: Win11Window {
    weak var controller: ExplorerWindowController?
    override func performKeyEquivalent(with e: NSEvent) -> Bool {
        if controller?.windowShortcut(e) == true { return true }
        return super.performKeyEquivalent(with: e)
    }
}

final class ExplorerRoot: NSView {
    weak var controller: ExplorerWindowController?
    override var isFlipped: Bool { true }
    override func layout() { super.layout(); controller?.layout() }
    override func draw(_ dirtyRect: NSRect) { Fluent.content.setFill(); bounds.fill() }
}

final class ExplorerWindowController: NSObject, NSWindowDelegate, FileListHost {
    final class Tab {
        var location: Location
        var back: [Location] = [], forward: [Location] = []
        var selection: [URL] = []
        init(_ l: Location) { location = l }
    }

    let window: ExplorerWindow
    private let root = ExplorerRoot()
    private let strip = TabStripView()
    private let address = AddressBarView()
    private let commands = CommandBarView()
    private let navScroll = NSScrollView()
    private let nav = NavPaneView()
    private let status = StatusBarView()
    private lazy var details = DetailsView(host: self)
    private lazy var icons = IconsView(host: self)
    private let home = HomeView()
    private let thisPC = ThisPCView()
    private let emptyLabel = makeLabel("This folder is empty.", 12, color: Fluent.secondary)
    private var tabs: [Tab] = []
    private var current = 0
    private var tab: Tab { tabs[current] }
    private let watcher = FolderWatcher()
    private var search: FolderSearch?
    private var loadError: String?

    // View settings persist like Explorer's (per user, not per folder).
    private let d = UserDefaults.standard
    private(set) var sortKey: SortKey = SortKey(rawValue: UserDefaults.standard.string(forKey: "explorerSort") ?? "") ?? .name
    private(set) var sortAscending = UserDefaults.standard.object(forKey: "explorerSortAsc") as? Bool ?? true
    private var viewMode: String = UserDefaults.standard.string(forKey: "explorerView") ?? "details" // details|medium|large
    private var showHidden = UserDefaults.standard.bool(forKey: "explorerShowHidden")

    init(_ loc: Location) {
        window = ExplorerWindow(size: NSSize(width: 1040, height: 640))
        super.init()
        window.controller = self
        window.delegate = self
        window.appearance = Theme.appearance
        window.contentView = root
        root.controller = self
        tabs = [Tab(loc)]

        strip.captions = [CaptionButton(.minimize) { [weak self] _ in self?.window.miniaturize(nil) },
                          CaptionButton(.maximize) { [weak self] _ in self?.window.toggleMaximize() },
                          CaptionButton(.close) { [weak self] _ in self?.window.performClose(nil) }]
        strip.captions.forEach(strip.addSubview)
        strip.drag.onDoubleClick = { [weak self] in self?.window.toggleMaximize() }
        strip.onSelect = { [weak self] i in self?.switchTab(i) }
        strip.onClose = { [weak self] i in self?.closeTab(i) }
        strip.onNewTab = { [weak self] in self?.newTab(.home) }
        window.onMaximizeChange = { [weak self] in
            guard let self else { return }
            let c = self.strip.captions[1]; c.glyph = self.window.isWinMaximized ? 0xE923 : 0xE922
            c.toolTip = self.window.isWinMaximized ? "Restore Down" : "Maximize"; c.needsDisplay = true
        }

        address.back.onClick = { [weak self] _ in self?.goBack() }
        address.forward.onClick = { [weak self] _ in self?.goForward() }
        address.up.onClick = { [weak self] _ in self?.goUp() }
        address.refresh.onClick = { [weak self] _ in self?.reload() }
        address.crumbs.onNavigate = { [weak self] l in self?.navigate(l) }
        address.crumbs.onTypedPath = { [weak self] p in self?.typedPath(p) }
        address.search.onSearch = { [weak self] q in self?.runSearch(q) }
        address.search.onClear = { [weak self] in
            guard let self, case .search(let u, _) = self.tab.location else { return }
            self.navigate(.folder(u))
        }

        commands.new.onClick = { [weak self] b in self?.newMenu(b) }
        commands.cut.onClick = { [weak self] _ in self?.copySelection(cut: true) }
        commands.copy.onClick = { [weak self] _ in self?.copySelection(cut: false) }
        commands.paste.onClick = { [weak self] _ in self?.pasteHere() }
        commands.rename.onClick = { [weak self] _ in self?.renameSelection() }
        commands.share.onClick = { [weak self] b in self?.share(from: b) }
        commands.delete.onClick = { [weak self] _ in self?.deleteSelection() }
        commands.sort.onClick = { [weak self] b in self?.sortMenu().popUp(positioning: nil, at: NSPoint(x: 0, y: b.bounds.height + 4), in: b) }
        commands.view.onClick = { [weak self] b in self?.viewMenu().popUp(positioning: nil, at: NSPoint(x: 0, y: b.bounds.height + 4), in: b) }
        commands.more.onClick = { [weak self] b in self?.moreMenu().popUp(positioning: nil, at: NSPoint(x: 0, y: b.bounds.height + 4), in: b) }

        status.detailsButton.onClick = { [weak self] _ in self?.setView("details") }
        status.iconsButton.onClick = { [weak self] _ in self?.setView("large") }

        navScroll.documentView = nav
        navScroll.drawsBackground = false; navScroll.hasVerticalScroller = true; navScroll.autohidesScrollers = true; navScroll.scrollerStyle = .overlay
        nav.onSelect = { [weak self] l, newTab in newTab ? self?.newTab(l) : self?.navigate(l) }
        nav.onDrop = { [weak self] urls, dir, copy in self?.dropFiles(urls, into: dir, copy: copy) ?? false }
        buildNav()

        home.onOpen = { [weak self] u, nt in nt ? self?.newTab(.folder(u)) : self?.open(FileItem(url: u), newTab: false) }
        home.onMenu = { [weak self] u in self?.itemMenu([FileItem(url: u)]) ?? NSMenu() }
        thisPC.onOpen = { [weak self] u, nt in nt ? self?.newTab(.folder(u)) : self?.navigate(.folder(u)) }

        for v in [strip, address, commands, navScroll, status, home, thisPC, details, icons, emptyLabel] as [NSView] { root.addSubview(v) }
        emptyLabel.alignment = .center

        NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: window, queue: .main) { [weak self] _ in
            self?.strip.captions.forEach { $0.needsDisplay = true }; ExplorerManager.shared.changed()
        }
        NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: window, queue: .main) { [weak self] _ in
            self?.strip.captions.forEach { $0.needsDisplay = true }; ExplorerManager.shared.changed()
        }
        for n in [NSWindow.didMiniaturizeNotification, NSWindow.didDeminiaturizeNotification] {
            NotificationCenter.default.addObserver(forName: n, object: window, queue: .main) { _ in ExplorerManager.shared.changed() }
        }
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("AppleInterfaceThemeChangedNotification"), object: nil, queue: .main) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { self?.themeChanged() }
        }
        navigate(loc, record: false)
    }

    func show(cascadeFrom other: NSWindow?) {
        window.center(on: NSScreen.main)
        if let o = other { window.setFrameTopLeftPoint(NSPoint(x: o.frame.minX + 26, y: o.frame.maxY - 26)) }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        currentList?.focus()
    }

    func windowWillClose(_ notification: Notification) {
        watcher.watch(nil) {}
        search?.cancel()
        ExplorerManager.shared.closed(self)
    }

    private func themeChanged() {
        window.appearance = Theme.appearance
        window.backgroundColor = Fluent.titleStrip
        buildNav()
        render()
        [root, strip, address, address.crumbs, address.search, commands, status, nav].forEach { $0.needsDisplay = true }
        root.subviews.forEach { $0.needsDisplay = true }
    }

    // MARK: Layout

    func layout() {
        let b = root.bounds
        strip.frame = NSRect(x: 0, y: 0, width: b.width, height: TabStripView.height)
        address.frame = NSRect(x: 0, y: strip.frame.maxY, width: b.width, height: 48)
        commands.frame = NSRect(x: 0, y: address.frame.maxY, width: b.width, height: 48)
        let statusH: CGFloat = 26
        status.frame = NSRect(x: 0, y: b.height - statusH, width: b.width, height: statusH)
        let top = commands.frame.maxY, h = status.frame.minY - top
        navScroll.frame = NSRect(x: 0, y: top, width: 220, height: h)
        nav.frame.size.width = 220
        let content = NSRect(x: 221, y: top, width: b.width - 221, height: h)
        for v in [home, thisPC, details, icons] as [NSView] { v.frame = content }
        emptyLabel.frame = NSRect(x: content.minX, y: content.minY + 60, width: content.width, height: 20)
    }

    // MARK: Navigation

    var currentFolder: URL? { if case .folder(let u) = tab.location { return u }; return nil }

    func navigate(_ loc: Location, record: Bool = true) {
        if record, loc != tab.location { tab.back.append(tab.location); tab.forward = [] }
        if case .folder(let u) = loc, !FileManager.default.fileExists(atPath: u.path) {
            FileOps.showError("File Explorer", "Windows can't find '\(u.path)'. Check the spelling and try again."); return
        }
        tab.location = loc
        if case .search = loc {} else { search?.cancel(); address.search.field.stringValue = "" }
        reload()
    }
    func goBack() { guard let l = tab.back.popLast() else { return }; tab.forward.append(tab.location); navigate(l, record: false) }
    func goForward() { guard let l = tab.forward.popLast() else { return }; tab.back.append(tab.location); navigate(l, record: false) }
    func goUp() {
        switch tab.location {
        case .folder(let u):
            if u.path == "/" || KnownFolders.known(u) != nil || KnownFolders.volumes.contains(where: { $0.path == u.path }) { navigate(KnownFolders.known(u) != nil ? .home : .thisPC) }
            else { navigate(.folder(u.deletingLastPathComponent())) }
        case .search(let u, _): navigate(.folder(u))
        case .home: break
        case .thisPC: navigate(.home)
        }
    }
    private func typedPath(_ p: String) {
        let t = p.trimmingCharacters(in: .whitespaces)
        switch t.lowercased() {
        case "", "home": navigate(.home); return
        case "this pc": navigate(.thisPC); return
        default: break
        }
        let path = (t as NSString).expandingTildeInPath
        if FileManager.default.fileExists(atPath: path) { open(FileItem(url: URL(fileURLWithPath: path)), newTab: false) }
        else { FileOps.showError("File Explorer", "Windows can't find '\(t)'. Check the spelling and try again.") }
    }

    func reload() {
        let loc = tab.location
        loadError = nil
        switch loc {
        case .folder(let u):
            do { setItems(try FileOps.list(u, showHidden: showHidden)) }
            catch { setItems([]); loadError = (error as NSError).code == NSFileReadNoPermissionError ? "You don't currently have permission to access this folder." : error.localizedDescription }
            watcher.watch(u) { [weak self] in self?.refreshKeepingSelection() }
        case .search(let u, let q):
            watcher.watch(nil) {}
            setItems([])
            search?.cancel(); search = FolderSearch()
            search?.run(in: u, text: q) { [weak self] urls in
                guard let self, self.tab.location == loc else { return }
                self.setItems(urls.map(FileItem.init)); self.render()
            }
        case .home: watcher.watch(nil) {}; home.reload()
        case .thisPC: watcher.watch(nil) {}; thisPC.reload()
        }
        render()
    }
    private func refreshKeepingSelection() {
        let sel = currentList?.selectedItems.map(\.url) ?? []
        if case .folder(let u) = tab.location { setItems((try? FileOps.list(u, showHidden: showHidden)) ?? []) }
        currentList?.select(urls: sel)
        updateStatus()
    }
    private var rawItems: [FileItem] = []
    private func setItems(_ items: [FileItem]) {
        rawItems = items
        let sorted = FileOps.sort(items, by: sortKey, ascending: sortAscending)
        details.items = sorted; icons.items = sorted
    }

    private var currentList: FileListView? {
        switch tab.location { case .folder, .search: return viewMode == "details" ? details : icons; default: return nil }
    }

    /// Shows the right view for the location and refreshes all chrome.
    private func render() {
        let loc = tab.location
        let list = currentList
        home.isHidden = loc != .home
        thisPC.isHidden = loc != .thisPC
        details.isHidden = !(list === details)
        icons.isHidden = !(list === icons)
        icons.iconSize = viewMode == "medium" ? 48 : 96
        emptyLabel.isHidden = !(list != nil && details.items.isEmpty)
        if case .search = loc { emptyLabel.stringValue = search == nil ? "" : "No items match your search." }
        else { emptyLabel.stringValue = loadError ?? "This folder is empty." }
        details.table.sortDescriptors = [NSSortDescriptor(key: sortKey.rawValue, ascending: sortAscending)]

        window.title = loc.title
        strip.tabs = tabs.map { TabStripView.Tab(title: $0.location.title, icon: $0.location.icon) }
        strip.selected = current
        address.crumbs.set(loc)
        address.back.isEnabled = !tab.back.isEmpty
        address.forward.isEnabled = !tab.forward.isEmpty
        address.up.isEnabled = loc != .home
        address.search.setPlaceholder("Search \(loc.folderURL.map(KnownFolders.displayName) ?? loc.title)")
        address.search.isHidden = false
        nav.selected = { if case .search(let u, _) = loc { return .folder(u) }; return loc }()
        status.iconMode = viewMode != "details"
        let canSelect = list != nil
        commands.paste.isEnabled = currentFolder != nil && pasteboardURLs() != nil
        commands.new.isEnabled = currentFolder != nil
        commands.sort.isEnabled = canSelect; commands.view.isEnabled = true
        selectionChanged()
        if !tab.selection.isEmpty { list?.select(urls: tab.selection) }
        ExplorerManager.shared.changed()
    }

    func selectionChanged() {
        let sel = currentList?.selectedItems ?? []
        tab.selection = sel.map(\.url)
        for b in [commands.cut, commands.copy, commands.rename, commands.share, commands.delete] { b.isEnabled = !sel.isEmpty }
        commands.rename.isEnabled = sel.count == 1
        updateStatus()
    }
    private func updateStatus() {
        let list = currentList
        switch tab.location {
        case .home: status.left = ""
        case .thisPC: status.left = "\(KnownFolders.volumes.count) items"
        default:
            let n = list?.items.count ?? 0
            var s = "\(n) item\(n == 1 ? "" : "s")"
            let sel = list?.selectedItems ?? []
            if !sel.isEmpty {
                s += "    |    \(sel.count) item\(sel.count == 1 ? "" : "s") selected"
                let bytes = sel.compactMap(\.size).reduce(0, +)
                if sel.allSatisfy({ $0.size != nil }) { s += "  \(FileItem.humanSize(bytes))" }
            }
            status.left = s
        }
    }

    // MARK: Tabs

    func newTab(_ loc: Location) {
        tabs.append(Tab(loc)); current = tabs.count - 1
        navigate(loc, record: false)
    }
    private func switchTab(_ i: Int) {
        guard tabs.indices.contains(i), i != current else { return }
        tab.selection = currentList?.selectedItems.map(\.url) ?? []
        current = i
        reload()
    }
    private func closeTab(_ i: Int) {
        guard tabs.indices.contains(i) else { return }
        if tabs.count == 1 { window.performClose(nil); return }
        tabs.remove(at: i)
        current = min(current >= i ? max(0, current - 1) : current, tabs.count - 1)
        reload()
    }

    // MARK: FileListHost

    func open(_ item: FileItem, newTab nt: Bool) {
        if item.isDir {
            if nt { newTab(.folder(item.url)) } else { navigate(.folder(item.url)) }
        } else if item.isApp {
            if ShellOpen.isFinder(item.url) { ExplorerManager.shared.newWindow() } else { TaskActions.launch(item.url) }
        } else {
            NSWorkspace.shared.open(item.url)
        }
    }

    func sortChanged(_ key: SortKey, ascending: Bool) {
        sortKey = key; sortAscending = ascending
        d.set(key.rawValue, forKey: "explorerSort"); d.set(ascending, forKey: "explorerSortAsc")
        let sel = currentList?.selectedItems.map(\.url) ?? []
        setItems(rawItems); currentList?.select(urls: sel)
    }

    func dropFiles(_ urls: [URL], into dir: URL, copy: Bool) -> Bool {
        FileOps.transfer(urls, to: dir, move: !copy) { [weak self] errs in
            if !errs.isEmpty { FileOps.showError(copy ? "Copy" : "Move", errs.joined(separator: "\n")) }
            self?.refreshKeepingSelection()
        }
        return true
    }

    func renameItem(_ item: FileItem, to name: String) {
        if let new = FileOps.rename(item.url, to: name) {
            refreshKeepingSelection(); currentList?.select(urls: [new])
        } else { refreshKeepingSelection() }
    }

    func handleKey(_ e: NSEvent) -> Bool {
        let mods = e.modifierFlags.intersection([.command, .control, .option, .shift])
        switch Int(e.keyCode) {
        case 36, 76: // Return / Enter: open
            let sel = currentList?.selectedItems ?? []
            if sel.count == 1 { open(sel[0], newTab: mods.contains(.command)) } else { sel.filter { !$0.isDir }.forEach { open($0, newTab: false) } }
            return true
        case 120: renameSelection(); return true // F2
        case 96: reload(); return true // F5
        case 51 where mods.isEmpty: goBack(); return true // Backspace = Back (Windows)
        case 51 where mods == .command: deleteSelection(); return true
        case 117: deleteSelection(); return true // Delete (fn⌫)
        default: return false
        }
    }

    /// Window-level shortcuts. Both ⌘ and Ctrl work, so Windows muscle memory carries over.
    func windowShortcut(_ e: NSEvent) -> Bool {
        let mods = e.modifierFlags.intersection([.command, .control, .option, .shift])
        let editingText = window.firstResponder is NSText
        let primary = mods == .command || mods == .control
        let ch = e.charactersIgnoringModifiers?.lowercased() ?? ""
        if primary {
            switch ch {
            case "t": newTab(.home); return true
            case "w": closeTab(current); return true
            case "n": ExplorerManager.shared.newWindow(tab.location); return true
            case "l": address.crumbs.beginEditing(); return true
            case "f", "e": address.search.focus(); return true
            case "r": reload(); return true
            case "[": goBack(); return true
            case "]": goForward(); return true
            default: break
            }
            if !editingText {
                switch ch {
                case "c": copySelection(cut: false); return true
                case "x": copySelection(cut: true); return true
                case "v": pasteHere(); return true
                case "a": currentList?.selectAll(); return true
                default: break
                }
            }
            if e.keyCode == 126 { goUp(); return true } // ⌘↑
        }
        if (mods == [.command, .shift] || mods == [.control, .shift]) && ch == "n" { newItem(folder: true); return true }
        if mods == .option || mods == .command {
            if e.keyCode == 123 { goBack(); return true }
            if e.keyCode == 124 { goForward(); return true }
        }
        if mods == .control && e.keyCode == 48 { switchTab((current + 1) % tabs.count); return true } // Ctrl+Tab
        return false
    }

    // MARK: Commands

    private var cutURLs: Set<String> = []
    private func copySelection(cut: Bool) {
        let urls = currentList?.selectedItems.map(\.url) ?? []
        guard !urls.isEmpty else { return }
        let pb = NSPasteboard.general
        pb.clearContents(); pb.writeObjects(urls as [NSURL])
        ExplorerClipboard.cut = cut ? Set(urls.map(\.path)) : []
        ExplorerClipboard.changeCount = pb.changeCount
        commands.paste.isEnabled = true
    }
    private func pasteboardURLs() -> [URL]? {
        let u = NSPasteboard.general.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]
        return (u?.isEmpty ?? true) ? nil : u
    }
    private func pasteHere() {
        guard let dir = currentFolder, let urls = pasteboardURLs() else { return }
        let isCut = NSPasteboard.general.changeCount == ExplorerClipboard.changeCount && !ExplorerClipboard.cut.isEmpty
            && urls.allSatisfy { ExplorerClipboard.cut.contains($0.path) }
        FileOps.transfer(urls, to: dir, move: isCut) { [weak self] errs in
            if !errs.isEmpty { FileOps.showError("Paste", errs.joined(separator: "\n")) }
            if isCut { ExplorerClipboard.cut = []; NSPasteboard.general.clearContents() }
            self?.refreshKeepingSelection()
            self?.currentList?.select(urls: urls.map { dir.appendingPathComponent($0.lastPathComponent) })
        }
    }
    private func renameSelection() {
        guard let it = currentList?.selectedItems.first else { return }
        currentList?.beginRename(it.url)
    }
    private func deleteSelection() {
        let urls = currentList?.selectedItems.map(\.url) ?? []
        FileOps.recycle(urls) { [weak self] in self?.refreshKeepingSelection() }
    }
    private func share(from b: NSView) {
        let urls = currentList?.selectedItems.map(\.url) ?? []
        guard !urls.isEmpty else { return }
        NSSharingServicePicker(items: urls).show(relativeTo: b.bounds, of: b, preferredEdge: .minY)
    }
    private func newItem(folder: Bool) {
        guard let dir = currentFolder else { return }
        let u = folder ? FileOps.uniqueNew(in: dir, base: "New folder") : FileOps.uniqueNew(in: dir, base: "New Text Document", ext: "txt")
        do {
            if folder { try FileManager.default.createDirectory(at: u, withIntermediateDirectories: false) }
            else { try Data().write(to: u, options: .withoutOverwriting) }
        } catch { FileOps.showError("New", error.localizedDescription); return }
        refreshKeepingSelection()
        currentList?.select(urls: [u])
        DispatchQueue.main.async { self.currentList?.beginRename(u) }
    }
    private func setView(_ mode: String) {
        viewMode = mode; d.set(mode, forKey: "explorerView")
        render(); currentList?.focus()
    }

    // MARK: Menus

    private func newMenu(_ b: NSView) {
        let m = NSMenu()
        let f = ClosureItem("Folder") { [weak self] in self?.newItem(folder: true) }
        f.image = WindowsAssets.icon("imageres/4").map(small)
        let t = ClosureItem("Text Document") { [weak self] in self?.newItem(folder: false) }
        t.image = WindowsAssets.icon("imageres/102").map(small)
        m.addItem(f); m.addItem(.separator()); m.addItem(t)
        themed(m).popUp(positioning: nil, at: NSPoint(x: 0, y: b.bounds.height + 4), in: b)
    }
    private func sortMenu() -> NSMenu {
        let m = NSMenu()
        for (k, t) in [(SortKey.name, "Name"), (.date, "Date modified"), (.kind, "Type"), (.size, "Size")] {
            let i = ClosureItem(t) { [weak self] in guard let s = self else { return }; s.sortChanged(k, ascending: s.sortAscending); s.render() }
            i.state = sortKey == k ? .on : .off; m.addItem(i)
        }
        m.addItem(.separator())
        for (asc, t) in [(true, "Ascending"), (false, "Descending")] {
            let i = ClosureItem(t) { [weak self] in guard let s = self else { return }; s.sortChanged(s.sortKey, ascending: asc); s.render() }
            i.state = sortAscending == asc ? .on : .off; m.addItem(i)
        }
        return themed(m)
    }
    private func viewMenu() -> NSMenu {
        let m = NSMenu()
        for (mode, t) in [("large", "Large icons"), ("medium", "Medium icons"), ("details", "Details")] {
            let i = ClosureItem(t) { [weak self] in self?.setView(mode) }; i.state = viewMode == mode ? .on : .off; m.addItem(i)
        }
        m.addItem(.separator())
        let show = NSMenuItem(title: "Show", action: nil, keyEquivalent: ""); let sm = NSMenu()
        let h = ClosureItem("Hidden items") { [weak self] in
            guard let s = self else { return }
            s.showHidden.toggle(); s.d.set(s.showHidden, forKey: "explorerShowHidden"); s.reload()
        }
        h.state = showHidden ? .on : .off; sm.addItem(h); show.submenu = sm; m.addItem(show)
        return themed(m)
    }
    private func moreMenu() -> NSMenu {
        let m = NSMenu()
        m.addItem(ClosureItem("Select all") { [weak self] in self?.currentList?.selectAll() })
        m.addItem(ClosureItem("Select none") { [weak self] in self?.currentList?.selectNone() })
        m.addItem(ClosureItem("Invert selection") { [weak self] in self?.currentList?.invertSelection() })
        m.addItem(.separator())
        if let dir = currentFolder {
            m.addItem(ClosureItem("Open in Terminal") { Self.openTerminal(dir) })
            m.addItem(ClosureItem("Copy address") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(dir.path, forType: .string) })
            m.addItem(ClosureItem("Open in macOS Finder") { NSWorkspace.shared.activateFileViewerSelecting([dir]) })
        }
        return themed(m)
    }

    func itemMenu(_ items: [FileItem]) -> NSMenu {
        let m = NSMenu()
        guard let first = items.first else { return backgroundMenu() }
        let open = ClosureItem("Open") { [weak self] in items.forEach { self?.open($0, newTab: false) } }
        open.attributedTitle = NSAttributedString(string: "Open", attributes: [.font: NSFont.boldSystemFont(ofSize: 13)]); m.addItem(open)
        if items.count == 1 && first.isDir {
            m.addItem(ClosureItem("Open in new tab") { [weak self] in self?.newTab(.folder(first.url)) })
            m.addItem(ClosureItem("Open in new window") { ExplorerManager.shared.newWindow(.folder(first.url)) })
        }
        if items.count == 1 && !first.isDir && !first.isApp, let apps = Optional(NSWorkspace.shared.urlsForApplications(toOpen: first.url)), !apps.isEmpty {
            let ow = NSMenuItem(title: "Open with", action: nil, keyEquivalent: ""); let sm = NSMenu()
            for a in apps.prefix(12) {
                let i = ClosureItem(FileManager.default.displayName(atPath: a.path).replacingOccurrences(of: ".app", with: "")) {
                    NSWorkspace.shared.open([first.url], withApplicationAt: a, configuration: NSWorkspace.OpenConfiguration())
                }
                i.image = small(IconTheme.icon(forAppAt: a)); sm.addItem(i)
            }
            ow.submenu = sm; m.addItem(ow)
        }
        if case .search = tab.location {
            m.addItem(ClosureItem("Open file location") { [weak self] in
                self?.navigate(.folder(first.url.deletingLastPathComponent())); self?.currentList?.select(urls: [first.url])
            })
        }
        m.addItem(.separator())
        m.addItem(ClosureItem("Cut") { [weak self] in self?.copySelection(cut: true) })
        m.addItem(ClosureItem("Copy") { [weak self] in self?.copySelection(cut: false) })
        if items.count == 1 { m.addItem(ClosureItem("Rename") { [weak self] in self?.renameSelection() }) }
        m.addItem(ClosureItem("Delete") { [weak self] in self?.deleteSelection() })
        m.addItem(.separator())
        m.addItem(ClosureItem("Copy as path") {
            NSPasteboard.general.clearContents(); NSPasteboard.general.setString(items.map { "\"\($0.url.path)\"" }.joined(separator: "\n"), forType: .string)
        })
        if items.count == 1 && first.isDir {
            m.addItem(ClosureItem("Open in Terminal") { Self.openTerminal(first.url) })
        }
        m.addItem(ClosureItem("Properties") { Self.properties(items) })
        return m
    }

    func backgroundMenu() -> NSMenu {
        let m = NSMenu()
        let view = NSMenuItem(title: "View", action: nil, keyEquivalent: ""); view.submenu = viewMenu(); m.addItem(view)
        let sort = NSMenuItem(title: "Sort by", action: nil, keyEquivalent: ""); sort.submenu = sortMenu(); m.addItem(sort)
        m.addItem(ClosureItem("Refresh") { [weak self] in self?.reload() })
        m.addItem(.separator())
        let p = ClosureItem("Paste") { [weak self] in self?.pasteHere() }
        p.isEnabled = pasteboardURLs() != nil; m.addItem(p)
        if currentFolder != nil {
            let new = NSMenuItem(title: "New", action: nil, keyEquivalent: ""); let nm = NSMenu()
            nm.addItem(ClosureItem("Folder") { [weak self] in self?.newItem(folder: true) })
            nm.addItem(ClosureItem("Text Document") { [weak self] in self?.newItem(folder: false) })
            new.submenu = nm; m.addItem(new)
            m.addItem(.separator())
            if let dir = currentFolder {
                m.addItem(ClosureItem("Open in Terminal") { Self.openTerminal(dir) })
                m.addItem(ClosureItem("Properties") { Self.properties([FileItem(url: dir)]) })
            }
        }
        m.autoenablesItems = false
        return m
    }

    private func small(_ i: NSImage) -> NSImage { let c = i.copy() as! NSImage; c.size = NSSize(width: 16, height: 16); return c }

    static func openTerminal(_ dir: URL) {
        let term = URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app")
        NSWorkspace.shared.open([dir], withApplicationAt: term, configuration: NSWorkspace.OpenConfiguration())
    }

    /// Windows "Properties" summary (type, location, size, dates).
    static func properties(_ items: [FileItem]) {
        let a = NSAlert()
        a.icon = items.first?.icon
        if items.count == 1, let it = items.first {
            a.messageText = it.name
            var size = it.size ?? 0
            if it.isDir, let e = FileManager.default.enumerator(at: it.url, includingPropertiesForKeys: [.fileSizeKey]) {
                var n = 0
                for case let u as URL in e { size += Int64((try? u.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0); n += 1; if n > 50_000 { break } }
            }
            let created = (try? it.url.resourceValues(forKeys: [.creationDateKey]).creationDate).flatMap { $0 }.map { FileItem.dateFormat.string(from: $0) } ?? ""
            a.informativeText = """
            Type:\t\t\(it.kind)
            Location:\t\(it.url.deletingLastPathComponent().path)
            Size:\t\t\(FileItem.humanSize(size)) (\(FileItem.grouping.string(from: NSNumber(value: size)) ?? "") bytes)
            Created:\t\t\(created)
            Modified:\t\(it.dateColumn)
            """
        } else {
            a.messageText = "\(items.count) items"
            a.informativeText = "Size: \(FileItem.humanSize(items.compactMap(\.size).reduce(0, +)))"
        }
        a.runModal()
    }

    // MARK: Navigation pane

    private func buildNav() {
        var e: [NavPaneView.Entry?] = [
            .init(title: "Home", icon: KnownFolders.homeIcon, loc: .home, pinned: false, indent: 0),
            nil,
        ]
        e += KnownFolders.pinned.map { .init(title: $0.name, icon: WindowsAssets.icon($0.icon), loc: .folder($0.url), pinned: true, indent: 0) }
        e.append(nil)
        e.append(.init(title: "This PC", icon: WindowsAssets.icon("imageres/109"), loc: .thisPC, pinned: false, indent: 0))
        e += KnownFolders.volumes.map { .init(title: KnownFolders.driveName(for: $0), icon: KnownFolders.icon(for: $0), loc: .folder($0), pinned: false, indent: 1) }
        e.append(.init(title: FileManager.default.displayName(atPath: KnownFolders.home.path), icon: WindowsAssets.icon("imageres/1029"), loc: .folder(KnownFolders.home), pinned: false, indent: 0))
        nav.entries = e
    }

    // MARK: Search

    private func runSearch(_ q: String) {
        let base: URL
        switch tab.location {
        case .folder(let u), .search(let u, _): base = u
        default: base = KnownFolders.home
        }
        navigate(.search(base, q))
    }
}

enum ExplorerClipboard {
    static var cut: Set<String> = []
    static var changeCount = -1
}
