import AppKit

protocol FileListHost: AnyObject {
    var currentFolder: URL? { get }
    func open(_ item: FileItem, newTab: Bool)
    func itemMenu(_ items: [FileItem]) -> NSMenu
    func backgroundMenu() -> NSMenu
    func selectionChanged()
    func dropFiles(_ urls: [URL], into dir: URL, copy: Bool) -> Bool
    func renameItem(_ item: FileItem, to name: String)
    func handleKey(_ e: NSEvent) -> Bool
    func sortChanged(_ key: SortKey, ascending: Bool)
    var sortKey: SortKey { get }
    var sortAscending: Bool { get }
}

protocol FileListView: NSView {
    var items: [FileItem] { get set }
    var selectedItems: [FileItem] { get }
    func select(urls: [URL])
    func beginRename(_ url: URL)
    func focus()
    func selectAll()
    func selectNone()
    func invertSelection()
}

// MARK: - Details view

final class DetailsView: NSScrollView, FileListView, NSTableViewDataSource, NSTableViewDelegate, NSTextFieldDelegate {
    weak var host: FileListHost?
    let table = FileTableView()
    var items: [FileItem] = [] { didSet { table.reloadData() } }
    private var renaming: URL?

    init(host: FileListHost) {
        self.host = host
        super.init(frame: .zero)
        drawsBackground = false
        hasVerticalScroller = true; autohidesScrollers = true; scrollerStyle = .overlay
        table.host = host
        table.style = .plain
        table.backgroundColor = .clear
        table.rowHeight = 30
        table.intercellSpacing = NSSize(width: 0, height: 0)
        table.allowsMultipleSelection = true
        table.allowsColumnReordering = true
        table.usesAlternatingRowBackgroundColors = false
        table.gridStyleMask = []
        table.focusRingType = .none
        table.selectionHighlightStyle = .regular
        table.headerView = FluentHeaderView(frame: NSRect(x: 0, y: 0, width: 100, height: 32))
        for (id, title, w, key) in [("name", "Name", 300.0, SortKey.name), ("date", "Date modified", 160.0, .date),
                                    ("kind", "Type", 150.0, .kind), ("size", "Size", 90.0, .size)] {
            let c = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id))
            c.headerCell = FluentHeaderCell(textCell: title)
            c.width = w; c.minWidth = 60
            c.sortDescriptorPrototype = NSSortDescriptor(key: key.rawValue, ascending: true)
            table.addTableColumn(c)
        }
        table.dataSource = self; table.delegate = self
        table.target = self; table.doubleAction = #selector(doubleClicked)
        table.registerForDraggedTypes([.fileURL])
        table.setDraggingSourceOperationMask([.copy, .move], forLocal: false)
        table.setDraggingSourceOperationMask([.copy, .move], forLocal: true)
        table.draggingDestinationFeedbackStyle = .regular
        documentView = table
    }
    required init?(coder: NSCoder) { fatalError() }

    var selectedItems: [FileItem] { table.selectedRowIndexes.compactMap { items.indices.contains($0) ? items[$0] : nil } }
    func select(urls: [URL]) {
        let set = Set(urls.map(\.standardizedFileURL.path))
        let idx = IndexSet(items.indices.filter { set.contains(items[$0].url.standardizedFileURL.path) })
        table.selectRowIndexes(idx, byExtendingSelection: false)
        if let f = idx.first { table.scrollRowToVisible(f) }
    }
    func focus() { window?.makeFirstResponder(table) }
    func selectAll() { table.selectAll(nil) }
    func selectNone() { table.deselectAll(nil) }
    func invertSelection() {
        let cur = table.selectedRowIndexes
        table.selectRowIndexes(IndexSet(items.indices.filter { !cur.contains($0) }), byExtendingSelection: false)
    }

    @objc private func doubleClicked() {
        let r = table.clickedRow
        guard items.indices.contains(r) else { return }
        host?.open(items[r], newTab: false)
    }

    func numberOfRows(in tableView: NSTableView) -> Int { items.count }
    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? { FluentRowView() }
    func tableView(_ tableView: NSTableView, viewFor col: NSTableColumn?, row: Int) -> NSView? {
        guard let col, items.indices.contains(row) else { return nil }
        let it = items[row]
        let id = col.identifier
        let cell = tableView.makeView(withIdentifier: id, owner: nil) as? NSTableCellView ?? {
            let c = NSTableCellView(); c.identifier = id
            let tf = NSTextField(labelWithString: "")
            tf.lineBreakMode = .byTruncatingTail; tf.translatesAutoresizingMaskIntoConstraints = false
            tf.delegate = self
            c.addSubview(tf); c.textField = tf
            if id.rawValue == "name" {
                let iv = NSImageView(); iv.translatesAutoresizingMaskIntoConstraints = false; iv.imageScaling = .scaleProportionallyUpOrDown
                c.addSubview(iv); c.imageView = iv
                NSLayoutConstraint.activate([iv.leadingAnchor.constraint(equalTo: c.leadingAnchor, constant: 12), iv.centerYAnchor.constraint(equalTo: c.centerYAnchor),
                                             iv.widthAnchor.constraint(equalToConstant: 16), iv.heightAnchor.constraint(equalToConstant: 16),
                                             tf.leadingAnchor.constraint(equalTo: iv.trailingAnchor, constant: 10)])
            } else {
                tf.leadingAnchor.constraint(equalTo: c.leadingAnchor, constant: 10).isActive = true
            }
            NSLayoutConstraint.activate([tf.trailingAnchor.constraint(equalTo: c.trailingAnchor, constant: -6), tf.centerYAnchor.constraint(equalTo: c.centerYAnchor)])
            return c
        }()
        let tf = cell.textField!
        tf.font = Theme.font(12)
        tf.isEditable = false
        switch id.rawValue {
        case "name": tf.stringValue = it.name; tf.textColor = Fluent.text; cell.imageView?.image = it.icon
        case "date": tf.stringValue = it.dateColumn; tf.textColor = Fluent.secondary
        case "kind": tf.stringValue = it.kind; tf.textColor = Fluent.secondary
        default: tf.stringValue = it.sizeColumn; tf.textColor = Fluent.secondary; tf.alignment = .right
        }
        return cell
    }
    func tableViewSelectionDidChange(_ notification: Notification) { host?.selectionChanged() }
    func tableView(_ tableView: NSTableView, sortDescriptorsDidChange oldDescriptors: [NSSortDescriptor]) {
        guard let d = tableView.sortDescriptors.first, let k = d.key, let key = SortKey(rawValue: k) else { return }
        host?.sortChanged(key, ascending: d.ascending)
        tableView.headerView?.needsDisplay = true
    }

    // Drag out / drop in
    func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting? { items[row].url as NSURL }
    func tableView(_ tableView: NSTableView, validateDrop info: NSDraggingInfo, proposedRow row: Int, proposedDropOperation op: NSTableView.DropOperation) -> NSDragOperation {
        guard let urls = info.draggingPasteboard.readObjects(forClasses: [NSURL.self]) as? [URL], let first = urls.first else { return [] }
        var dest = host?.currentFolder
        if op == .on, items.indices.contains(row), items[row].isDir, !urls.contains(items[row].url) { dest = items[row].url }
        else { tableView.setDropRow(-1, dropOperation: .on) }
        guard let d = dest else { return [] }
        if urls.allSatisfy({ $0.deletingLastPathComponent().standardizedFileURL.path == d.standardizedFileURL.path }) && info.draggingSource as? NSTableView === tableView { return [] }
        return ExplorerDrag.operation(sources: first, dest: d, mask: info.draggingSourceOperationMask)
    }
    func tableView(_ tableView: NSTableView, acceptDrop info: NSDraggingInfo, row: Int, dropOperation: NSTableView.DropOperation) -> Bool {
        guard let urls = info.draggingPasteboard.readObjects(forClasses: [NSURL.self]) as? [URL], let first = urls.first else { return false }
        let dest = (row >= 0 && items.indices.contains(row) && items[row].isDir) ? items[row].url : host?.currentFolder
        guard let d = dest else { return false }
        return host?.dropFiles(urls, into: d, copy: ExplorerDrag.operation(sources: first, dest: d, mask: info.draggingSourceOperationMask) == .copy) ?? false
    }

    // Inline rename (F2)
    func beginRename(_ url: URL) {
        guard let row = items.firstIndex(where: { $0.url.standardizedFileURL.path == url.standardizedFileURL.path }),
              let cell = table.view(atColumn: 0, row: row, makeIfNecessary: true) as? NSTableCellView, let tf = cell.textField else { return }
        table.scrollRowToVisible(row)
        renaming = items[row].url
        tf.stringValue = items[row].url.lastPathComponent
        tf.isEditable = true; tf.isBordered = true; tf.drawsBackground = true; tf.backgroundColor = Fluent.dark ? Fluent.color(0x1F1F1F) : .white
        window?.makeFirstResponder(tf)
        if let ed = tf.currentEditor() {
            let name = tf.stringValue as NSString
            let ext = (name.pathExtension as NSString).length
            ed.selectedRange = NSRange(location: 0, length: ext > 0 && !items[row].isDir ? name.length - ext - 1 : name.length)
        }
    }
    func controlTextDidEndEditing(_ obj: Notification) {
        guard let tf = obj.object as? NSTextField, tf.isEditable, let u = renaming else { return }
        renaming = nil
        tf.isEditable = false; tf.isBordered = false; tf.drawsBackground = false
        let cancelled = (obj.userInfo?["NSTextMovement"] as? Int) == NSTextMovement.cancel.rawValue
        if let it = items.first(where: { $0.url == u }) {
            if cancelled || tf.stringValue == u.lastPathComponent { tf.stringValue = it.name }
            else { host?.renameItem(it, to: tf.stringValue) }
        }
        focus()
    }
    func control(_ control: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
        if sel == #selector(NSResponder.cancelOperation(_:)), let tf = control as? NSTextField {
            tf.stringValue = renaming?.lastPathComponent ?? tf.stringValue
            window?.makeFirstResponder(table); return true
        }
        return false
    }
}

final class FileTableView: NSTableView {
    weak var host: FileListHost?
    override func keyDown(with e: NSEvent) { if host?.handleKey(e) != true { super.keyDown(with: e) } }
    override func menu(for event: NSEvent) -> NSMenu? {
        let row = self.row(at: convert(event.locationInWindow, from: nil))
        guard let host else { return nil }
        if row < 0 { deselectAll(nil); return themed(host.backgroundMenu()) }
        if !selectedRowIndexes.contains(row) { selectRowIndexes([row], byExtendingSelection: false) }
        return themed(host.itemMenu(selectedRowIndexes.compactMap { (dataSource as? DetailsView)?.items[$0] }))
    }
    override func mouseDown(with event: NSEvent) {
        if row(at: convert(event.locationInWindow, from: nil)) < 0 { deselectAll(nil) }
        super.mouseDown(with: event)
    }
    override func drawBackground(inClipRect clipRect: NSRect) { Fluent.content.setFill(); clipRect.fill() }
    // hover tracking for row highlight
    private var hoverRow = -1
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.filter { $0.owner === self }.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseMoved(with event: NSEvent) { setHover(row(at: convert(event.locationInWindow, from: nil))) }
    override func mouseExited(with event: NSEvent) { setHover(-1) }
    private func setHover(_ r: Int) {
        guard r != hoverRow else { return }
        if hoverRow >= 0, hoverRow < numberOfRows, let v = rowView(atRow: hoverRow, makeIfNecessary: false) as? FluentRowView { v.hovered = false }
        hoverRow = r
        if r >= 0, let v = rowView(atRow: r, makeIfNecessary: false) as? FluentRowView { v.hovered = true }
    }
}

func themed(_ m: NSMenu) -> NSMenu { m.appearance = Theme.appearance; return m }

final class FluentRowView: NSTableRowView {
    var hovered = false { didSet { needsDisplay = true } }
    override func drawBackground(in dirtyRect: NSRect) {
        if hovered && !isSelected { Fluent.rowHover.setFill(); NSBezierPath(roundedRect: bounds.insetBy(dx: 4, dy: 1), xRadius: 4, yRadius: 4).fill() }
    }
    override func drawSelection(in dirtyRect: NSRect) {
        (hovered ? Fluent.rowSelectedHover : Fluent.rowSelected).setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 4, dy: 1), xRadius: 4, yRadius: 4).fill()
    }
    override var isEmphasized: Bool { get { false } set {} }
    override func drawDraggingDestinationFeedback(in dirtyRect: NSRect) {
        Fluent.rowSelected.setFill(); NSBezierPath(roundedRect: bounds.insetBy(dx: 4, dy: 1), xRadius: 4, yRadius: 4).fill()
    }
}

/// Windows column header: flat, 12 px secondary text, separators, sort chevron above the title.
final class FluentHeaderCell: NSTableHeaderCell {
    override func draw(withFrame cellFrame: NSRect, in controlView: NSView) {
        Fluent.content.setFill(); cellFrame.fill()
        let a: [NSAttributedString.Key: Any] = [.font: Theme.font(12), .foregroundColor: Fluent.secondary]
        let h = (stringValue as NSString).size(withAttributes: a).height
        (stringValue as NSString).draw(in: NSRect(x: cellFrame.minX + 10, y: cellFrame.midY - h / 2, width: cellFrame.width - 16, height: h), withAttributes: a)
        Fluent.fieldStroke.setFill(); NSRect(x: cellFrame.maxX - 1, y: cellFrame.minY + 6, width: 1, height: cellFrame.height - 12).fill()
        if let hv = controlView as? NSTableHeaderView, let tv = hv.tableView, let d = tv.sortDescriptors.first,
           let col = tv.tableColumns.first(where: { $0.headerCell === self }), col.sortDescriptorPrototype?.key == d.key {
            Fluent.drawGlyph(d.ascending ? 0xE70E : 0xE70D, in: NSRect(x: cellFrame.midX - 6, y: cellFrame.minY, width: 12, height: 9), size: 8, color: Fluent.secondary)
        }
    }
    override func drawSortIndicator(withFrame cellFrame: NSRect, in controlView: NSView, ascending: Bool, priority: Int) {}
}
final class FluentHeaderView: NSTableHeaderView {
    override func draw(_ dirtyRect: NSRect) {
        Fluent.content.setFill(); bounds.fill()
        super.draw(dirtyRect)
    }
}

// MARK: - Icons view (Medium / Large icons)

final class IconsView: NSScrollView, FileListView, NSCollectionViewDataSource, NSCollectionViewDelegate {
    weak var host: FileListHost?
    let grid = FileCollectionView()
    var iconSize: CGFloat = 96 { didSet { if oldValue != iconSize { applyLayout() } } }
    var items: [FileItem] = [] { didSet { grid.reloadData() } }

    init(host: FileListHost) {
        self.host = host
        super.init(frame: .zero)
        drawsBackground = true; backgroundColor = Fluent.content
        hasVerticalScroller = true; autohidesScrollers = true; scrollerStyle = .overlay
        grid.host = host
        grid.isSelectable = true; grid.allowsMultipleSelection = true
        grid.backgroundColors = [.clear]
        grid.register(FileIconItem.self, forItemWithIdentifier: FileIconItem.id)
        grid.dataSource = self; grid.delegate = self
        grid.registerForDraggedTypes([.fileURL])
        grid.setDraggingSourceOperationMask([.copy, .move], forLocal: false)
        grid.setDraggingSourceOperationMask([.copy, .move], forLocal: true)
        applyLayout()
        documentView = grid
    }
    required init?(coder: NSCoder) { fatalError() }
    private func applyLayout() {
        let l = NSCollectionViewFlowLayout()
        l.itemSize = NSSize(width: iconSize + 28, height: iconSize + 48)
        l.minimumInteritemSpacing = 2; l.minimumLineSpacing = 2
        l.sectionInset = NSEdgeInsets(top: 8, left: 12, bottom: 8, right: 12)
        grid.collectionViewLayout = l
        grid.register(FileIconItem.self, forItemWithIdentifier: FileIconItem.id) // setting a layout drops registrations
        grid.reloadData()
    }

    var selectedItems: [FileItem] { grid.selectionIndexPaths.map(\.item).sorted().compactMap { items.indices.contains($0) ? items[$0] : nil } }
    func select(urls: [URL]) {
        let set = Set(urls.map(\.standardizedFileURL.path))
        let ip = Set(items.indices.filter { set.contains(items[$0].url.standardizedFileURL.path) }.map { IndexPath(item: $0, section: 0) })
        grid.selectionIndexPaths = ip
        if let f = ip.first { grid.scrollToItems(at: [f], scrollPosition: .nearestHorizontalEdge) }
        host?.selectionChanged()
    }
    func beginRename(_ url: URL) {
        guard let i = items.firstIndex(where: { $0.url == url }) else { return }
        select(urls: [url])
        (grid.item(at: IndexPath(item: i, section: 0)) as? FileIconItem)?.beginRename { [weak self] name in
            guard let self, let it = self.items.first(where: { $0.url == url }) else { return }
            if let name { self.host?.renameItem(it, to: name) }
            self.focus()
        }
    }
    func focus() { window?.makeFirstResponder(grid) }
    func selectAll() { grid.selectAll(nil); host?.selectionChanged() }
    func selectNone() { grid.deselectAll(nil); host?.selectionChanged() }
    func invertSelection() {
        let cur = Set(grid.selectionIndexPaths.map(\.item))
        grid.selectionIndexPaths = Set(items.indices.filter { !cur.contains($0) }.map { IndexPath(item: $0, section: 0) })
        host?.selectionChanged()
    }

    func collectionView(_ cv: NSCollectionView, numberOfItemsInSection section: Int) -> Int { items.count }
    func collectionView(_ cv: NSCollectionView, itemForRepresentedObjectAt ip: IndexPath) -> NSCollectionViewItem {
        let v = cv.makeItem(withIdentifier: FileIconItem.id, for: ip) as! FileIconItem
        v.configure(items[ip.item], iconSize: iconSize)
        return v
    }
    func collectionView(_ cv: NSCollectionView, didSelectItemsAt ip: Set<IndexPath>) { host?.selectionChanged() }
    func collectionView(_ cv: NSCollectionView, didDeselectItemsAt ip: Set<IndexPath>) { host?.selectionChanged() }
    func collectionView(_ cv: NSCollectionView, pasteboardWriterForItemAt ip: IndexPath) -> NSPasteboardWriting? { items[ip.item].url as NSURL }
    func collectionView(_ cv: NSCollectionView, validateDrop info: NSDraggingInfo, proposedIndexPath ip: AutoreleasingUnsafeMutablePointer<NSIndexPath>,
                        dropOperation op: UnsafeMutablePointer<NSCollectionView.DropOperation>) -> NSDragOperation {
        guard let urls = info.draggingPasteboard.readObjects(forClasses: [NSURL.self]) as? [URL], let first = urls.first else { return [] }
        let i = ip.pointee.item
        var dest = host?.currentFolder
        if op.pointee == .on, items.indices.contains(i), items[i].isDir, !urls.contains(items[i].url) { dest = items[i].url }
        else if info.draggingSource as? NSCollectionView === cv { return [] }
        guard let d = dest else { return [] }
        return ExplorerDrag.operation(sources: first, dest: d, mask: info.draggingSourceOperationMask)
    }
    func collectionView(_ cv: NSCollectionView, acceptDrop info: NSDraggingInfo, indexPath ip: IndexPath, dropOperation op: NSCollectionView.DropOperation) -> Bool {
        guard let urls = info.draggingPasteboard.readObjects(forClasses: [NSURL.self]) as? [URL], let first = urls.first else { return false }
        let dest = (op == .on && items.indices.contains(ip.item) && items[ip.item].isDir) ? items[ip.item].url : host?.currentFolder
        guard let d = dest else { return false }
        return host?.dropFiles(urls, into: d, copy: ExplorerDrag.operation(sources: first, dest: d, mask: info.draggingSourceOperationMask) == .copy) ?? false
    }
}

final class FileCollectionView: NSCollectionView {
    weak var host: FileListHost?
    override func keyDown(with e: NSEvent) { if host?.handleKey(e) != true { super.keyDown(with: e) } }
    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        if event.clickCount == 2, let ip = indexPathForItem(at: p), let v = dataSource as? IconsView, v.items.indices.contains(ip.item) {
            host?.open(v.items[ip.item], newTab: false); return
        }
        super.mouseDown(with: event)
    }
    override func menu(for event: NSEvent) -> NSMenu? {
        guard let host, let v = dataSource as? IconsView else { return nil }
        let p = convert(event.locationInWindow, from: nil)
        guard let ip = indexPathForItem(at: p) else { deselectAll(nil); host.selectionChanged(); return themed(host.backgroundMenu()) }
        if !selectionIndexPaths.contains(ip) { selectionIndexPaths = [ip]; host.selectionChanged() }
        return themed(host.itemMenu(v.selectedItems))
    }
}

final class FileIconItem: NSCollectionViewItem, NSTextFieldDelegate {
    static let id = NSUserInterfaceItemIdentifier("FileIconItem")
    private let icon = NSImageView()
    private let label = NSTextField(wrappingLabelWithString: "")
    private var size: CGFloat = 96
    private var renameDone: ((String?) -> Void)?
    private var original = ""

    override func loadView() {
        let v = FileTileView(); v.item = self
        icon.imageScaling = .scaleProportionallyUpOrDown
        label.alignment = .center; label.maximumNumberOfLines = 2; label.lineBreakMode = .byTruncatingTail
        label.font = Theme.font(12); label.delegate = self
        v.addSubview(icon); v.addSubview(label)
        view = v
    }
    func configure(_ it: FileItem, iconSize: CGFloat) {
        size = iconSize
        icon.image = it.icon
        label.stringValue = it.name; label.textColor = Fluent.text
        original = it.url.lastPathComponent
        view.needsLayout = true; view.needsDisplay = true
    }
    override func viewDidLayout() {
        super.viewDidLayout()
        let b = view.bounds
        icon.frame = NSRect(x: (b.width - size) / 2, y: b.height - 6 - size, width: size, height: size)
        label.frame = NSRect(x: 4, y: 4, width: b.width - 8, height: b.height - size - 14)
    }
    override var isSelected: Bool { didSet { view.needsDisplay = true } }
    func beginRename(_ done: @escaping (String?) -> Void) {
        renameDone = done
        label.stringValue = original
        label.isEditable = true; label.isBordered = true; label.drawsBackground = true
        label.backgroundColor = Fluent.dark ? Fluent.color(0x1F1F1F) : .white
        view.window?.makeFirstResponder(label)
        if let ed = label.currentEditor() {
            let ns = original as NSString, ext = (ns.pathExtension as NSString).length
            ed.selectedRange = NSRange(location: 0, length: ext > 0 ? ns.length - ext - 1 : ns.length)
        }
    }
    func controlTextDidEndEditing(_ obj: Notification) {
        guard label.isEditable else { return }
        label.isEditable = false; label.isBordered = false; label.drawsBackground = false
        let cancelled = (obj.userInfo?["NSTextMovement"] as? Int) == NSTextMovement.cancel.rawValue
        let new = label.stringValue
        renameDone?(cancelled || new == original ? nil : new); renameDone = nil
    }
}

final class FileTileView: NSView {
    weak var item: FileIconItem?
    private var hovered = false { didSet { needsDisplay = true } }
    override func updateTrackingAreas() {
        super.updateTrackingAreas(); trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }
    override func draw(_ dirtyRect: NSRect) {
        let sel = item?.isSelected ?? false
        guard sel || hovered else { return }
        (sel ? (hovered ? Fluent.rowSelectedHover : Fluent.rowSelected) : Fluent.rowHover).setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 4, yRadius: 4).fill()
    }
}

// MARK: - Home and This PC

/// Explorer "Home": Quick access tiles plus Recent files.
final class HomeView: NSScrollView {
    var onOpen: ((URL, Bool) -> Void)?
    var onMenu: ((URL) -> NSMenu)?
    private let doc = FlippedView()
    private var query: SpotlightQuery?

    init() {
        super.init(frame: .zero)
        drawsBackground = true; backgroundColor = Fluent.content
        hasVerticalScroller = true; autohidesScrollers = true; scrollerStyle = .overlay
        documentView = doc
    }
    required init?(coder: NSCoder) { fatalError() }

    func reload() {
        backgroundColor = Fluent.content
        query?.cancel()
        query = SpotlightQuery.recent(limit: 20)
        query?.run { [weak self] urls in self?.build(recent: urls) }
        build(recent: [])
    }
    override func layout() { super.layout(); doc.frame.size.width = contentSize.width; relayout() }

    private var tiles: [NSView] = [], rows: [NSView] = [], headers: [NSTextField] = []
    private func build(recent: [URL]) {
        doc.subviews.forEach { $0.removeFromSuperview() }
        headers = [makeLabel("Quick access", 14, .semibold, color: Fluent.text), makeLabel("Recent", 14, .semibold, color: Fluent.text)]
        headers.forEach(doc.addSubview)
        tiles = KnownFolders.pinned.map { k in
            let t = HomeTile(title: k.name, sub: "Stored locally", icon: WindowsAssets.icon(k.icon))
            t.onOpen = { [weak self] nt in self?.onOpen?(k.url, nt) }
            t.onMenu = { [weak self] in self?.onMenu?(k.url) }
            doc.addSubview(t); return t
        }
        let header = RecentRow(item: nil); doc.addSubview(header)
        rows = [header] + recent.map { u in
            let r = RecentRow(item: FileItem(url: u))
            r.onOpen = { [weak self] in self?.onOpen?(u, false) }
            r.onMenu = { [weak self] in self?.onMenu?(u) }
            doc.addSubview(r); return r
        }
        relayout()
    }
    private func relayout() {
        let w = doc.frame.width
        var y: CGFloat = 16
        headers.first?.frame = NSRect(x: 24, y: y, width: 300, height: 20); y += 32
        let tw: CGFloat = 220, th: CGFloat = 64
        let cols = max(1, Int((w - 32) / (tw + 8)))
        for (i, t) in tiles.enumerated() {
            t.frame = NSRect(x: 16 + CGFloat(i % cols) * (tw + 8), y: y + CGFloat(i / cols) * (th + 6), width: tw, height: th)
        }
        y += CGFloat((tiles.count + cols - 1) / cols) * (th + 6) + 20
        if headers.count > 1 { headers[1].frame = NSRect(x: 24, y: y, width: 300, height: 20) }
        y += 30
        for r in rows { r.frame = NSRect(x: 8, y: y, width: w - 16, height: 30); y += 30 }
        doc.frame.size.height = max(y + 16, contentSize.height)
    }
}

final class HomeTile: NSView {
    let title: String, sub: String, icon: NSImage?
    var onOpen: ((Bool) -> Void)?
    var onMenu: (() -> NSMenu?)?
    private var hovered = false { didSet { needsDisplay = true } }
    override var isFlipped: Bool { true }
    init(title: String, sub: String, icon: NSImage?) { self.title = title; self.sub = sub; self.icon = icon; super.init(frame: .zero) }
    required init?(coder: NSCoder) { fatalError() }
    override func updateTrackingAreas() {
        super.updateTrackingAreas(); trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }
    override func mouseDown(with event: NSEvent) { if event.clickCount == 2 { onOpen?(false) } }
    override func otherMouseUp(with event: NSEvent) { onOpen?(true) }
    override func menu(for event: NSEvent) -> NSMenu? { onMenu?().map(themed) }
    override func draw(_ dirtyRect: NSRect) {
        if hovered { Fluent.rowHover.setFill(); NSBezierPath(roundedRect: bounds, xRadius: 4, yRadius: 4).fill() }
        icon?.draw(in: NSRect(x: 10, y: (bounds.height - 48) / 2, width: 48, height: 48), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        (title as NSString).draw(at: NSPoint(x: 68, y: 14), withAttributes: [.font: Theme.font(12), .foregroundColor: Fluent.text])
        (sub as NSString).draw(at: NSPoint(x: 68, y: 33), withAttributes: [.font: Theme.font(11), .foregroundColor: Fluent.secondary])
        Fluent.drawGlyph(0xE718, in: NSRect(x: 68 + (sub as NSString).size(withAttributes: [.font: Theme.font(11)]).width + 4, y: 33, width: 14, height: 15), size: 10, color: Fluent.secondary)
    }
}

final class RecentRow: NSView {
    let item: FileItem?
    var onOpen: (() -> Void)?
    var onMenu: (() -> NSMenu?)?
    private var hovered = false { didSet { needsDisplay = true } }
    override var isFlipped: Bool { true }
    init(item: FileItem?) { self.item = item; super.init(frame: .zero) }
    required init?(coder: NSCoder) { fatalError() }
    override func updateTrackingAreas() {
        super.updateTrackingAreas(); trackingAreas.forEach(removeTrackingArea)
        if item != nil { addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)) }
    }
    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }
    override func mouseDown(with event: NSEvent) { if event.clickCount == 2 { onOpen?() } }
    override func menu(for event: NSEvent) -> NSMenu? { onMenu?().map(themed) }
    override func draw(_ dirtyRect: NSRect) {
        if hovered { Fluent.rowHover.setFill(); NSBezierPath(roundedRect: bounds.insetBy(dx: 0, dy: 1), xRadius: 4, yRadius: 4).fill() }
        let w = bounds.width
        let cols: [(String, CGFloat, NSColor)]
        if let it = item {
            let loc = KnownFolders.displayName(it.url.deletingLastPathComponent())
            let used = (try? it.url.resourceValues(forKeys: [.contentAccessDateKey]).contentAccessDate) ?? it.date
            cols = [(it.name, 40, Fluent.text), (used.map { FileItem.dateFormat.string(from: $0) } ?? "", w * 0.5, Fluent.secondary), (loc, w * 0.72, Fluent.secondary)]
            it.icon.draw(in: NSRect(x: 14, y: 7, width: 16, height: 16), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        } else {
            cols = [("Name", 14, Fluent.secondary), ("Date accessed", w * 0.5, Fluent.secondary), ("Location", w * 0.72, Fluent.secondary)]
        }
        for (i, c) in cols.enumerated() {
            let maxW = (i + 1 < cols.count ? cols[i + 1].1 : w) - c.1 - 12
            let a: [NSAttributedString.Key: Any] = [.font: Theme.font(12), .foregroundColor: c.2,
                                                    .paragraphStyle: { let p = NSMutableParagraphStyle(); p.lineBreakMode = .byTruncatingTail; return p }()]
            (c.0 as NSString).draw(in: NSRect(x: c.1, y: 7, width: maxW, height: 17), withAttributes: a)
        }
    }
}

/// "This PC": Devices and drives with capacity bars.
final class ThisPCView: NSScrollView {
    var onOpen: ((URL, Bool) -> Void)?
    private let doc = FlippedView()
    init() {
        super.init(frame: .zero)
        drawsBackground = true; backgroundColor = Fluent.content
        hasVerticalScroller = true; autohidesScrollers = true
        documentView = doc
    }
    required init?(coder: NSCoder) { fatalError() }
    func reload() {
        backgroundColor = Fluent.content
        doc.subviews.forEach { $0.removeFromSuperview() }
        let h = makeLabel("Devices and drives", 14, .semibold, color: Fluent.text)
        h.frame = NSRect(x: 24, y: 16, width: 300, height: 20); doc.addSubview(h)
        for (i, v) in KnownFolders.volumes.enumerated() {
            let t = DriveTile(url: v)
            t.onOpen = { [weak self] nt in self?.onOpen?(v, nt) }
            t.frame = NSRect(x: 16 + CGFloat(i % 3) * 268, y: 48 + CGFloat(i / 3) * 72, width: 260, height: 64)
            doc.addSubview(t)
        }
        doc.frame = NSRect(x: 0, y: 0, width: 900, height: 48 + CGFloat((KnownFolders.volumes.count + 2) / 3) * 72 + 16)
    }
}

final class DriveTile: NSView {
    let url: URL
    var onOpen: ((Bool) -> Void)?
    private var hovered = false { didSet { needsDisplay = true } }
    override var isFlipped: Bool { true }
    init(url: URL) { self.url = url; super.init(frame: .zero) }
    required init?(coder: NSCoder) { fatalError() }
    override func updateTrackingAreas() {
        super.updateTrackingAreas(); trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }
    override func mouseDown(with event: NSEvent) { if event.clickCount == 2 { onOpen?(false) } }
    override func otherMouseUp(with event: NSEvent) { onOpen?(true) }
    override func draw(_ dirtyRect: NSRect) {
        if hovered { Fluent.rowHover.setFill(); NSBezierPath(roundedRect: bounds, xRadius: 4, yRadius: 4).fill() }
        KnownFolders.icon(for: url)?.draw(in: NSRect(x: 8, y: 8, width: 48, height: 48), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        (KnownFolders.driveName(for: url) as NSString).draw(at: NSPoint(x: 64, y: 8), withAttributes: [.font: Theme.font(12), .foregroundColor: Fluent.text])
        let v = try? url.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey])
        let total = Int64(v?.volumeTotalCapacity ?? 0)
        let free = v?.volumeAvailableCapacityForImportantUsage ?? Int64(v?.volumeAvailableCapacity ?? 0)
        let bar = NSRect(x: 64, y: 28, width: bounds.width - 76, height: 12)
        Fluent.fieldStroke.setFill(); bar.fill()
        if total > 0 {
            let used = CGFloat(total - free) / CGFloat(total)
            (used > 0.9 ? Fluent.color(0xDA3B01) : Theme.accent).setFill()
            NSRect(x: bar.minX, y: bar.minY, width: bar.width * used, height: bar.height).fill()
            let s = "\(FileItem.humanSize(free)) free of \(FileItem.humanSize(total))"
            (s as NSString).draw(at: NSPoint(x: 64, y: 43), withAttributes: [.font: Theme.font(11), .foregroundColor: Fluent.secondary])
        }
    }
}
