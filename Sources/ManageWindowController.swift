import AppKit

final class ManageWindowController: NSObject, NSTableViewDataSource, NSTableViewDelegate,
                                    NSSearchFieldDelegate, NSWindowDelegate, NSMenuDelegate {
    static let shared = ManageWindowController()

    private var window: NSWindow!
    private var table: NSTableView!
    private var search: NSSearchField!
    private var deleteButton: NSButton!
    private var countLabel: NSTextField!
    private var rows: [ClipItem] = []

    override init() {
        super.init()
        build()
        NotificationCenter.default.addObserver(self, selector: #selector(historyChanged),
                                              name: .clipHistoryChanged, object: nil)
    }

    private func build() {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 780, height: 460),
                          styleMask: [.titled, .closable, .resizable, .miniaturizable],
                          backing: .buffered, defer: false)
        window.title = "Cronologia appunti"
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()

        let content = NSView()
        window.contentView = content

        search = NSSearchField()
        search.placeholderString = "Filtra…"
        search.delegate = self
        search.sendsSearchStringImmediately = true

        table = NSTableView()
        table.rowHeight = 26
        table.usesAlternatingRowBackgroundColors = true
        table.allowsMultipleSelection = true
        table.style = .inset
        table.dataSource = self
        table.delegate = self

        let columns: [(String, String, CGFloat)] = [
            ("kind", "Tipo", 95),
            ("preview", "Contenuto", 360),
            ("app", "Origine", 120),
            ("date", "Data", 130),
            ("pin", "📌", 34),
        ]
        for (id, title, width) in columns {
            let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id))
            col.title = title
            col.width = width
            col.minWidth = 34
            table.addTableColumn(col)
        }

        let rowMenu = NSMenu()
        rowMenu.delegate = self
        table.menu = rowMenu

        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.borderType = .noBorder

        deleteButton = NSButton(title: "Elimina selezionati", target: self, action: #selector(deleteSelected))
        deleteButton.bezelStyle = .rounded
        deleteButton.isEnabled = false
        deleteButton.keyEquivalent = "\u{8}"
        deleteButton.keyEquivalentModifierMask = []

        let clearButton = NSButton(title: "Cancella tutto…", target: self, action: #selector(clearAll))
        clearButton.bezelStyle = .rounded

        countLabel = NSTextField(labelWithString: "")
        countLabel.font = .systemFont(ofSize: 11)
        countLabel.textColor = .secondaryLabelColor

        for v in [search, scroll, deleteButton, clearButton, countLabel] as [NSView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(v)
        }

        NSLayoutConstraint.activate([
            search.topAnchor.constraint(equalTo: content.topAnchor, constant: 12),
            search.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 14),
            search.widthAnchor.constraint(equalToConstant: 240),

            countLabel.centerYAnchor.constraint(equalTo: search.centerYAnchor),
            countLabel.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -14),

            scroll.topAnchor.constraint(equalTo: search.bottomAnchor, constant: 10),
            scroll.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 10),
            scroll.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -10),
            scroll.bottomAnchor.constraint(equalTo: deleteButton.topAnchor, constant: -10),

            deleteButton.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 14),
            deleteButton.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -12),

            clearButton.leadingAnchor.constraint(equalTo: deleteButton.trailingAnchor, constant: 8),
            clearButton.centerYAnchor.constraint(equalTo: deleteButton.centerYAnchor),
        ])
    }

    func showWindow() {
        reload()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    @objc private func historyChanged() {
        if window.isVisible { reload() }
    }

    private func reload() {
        let query = search.stringValue.trimmingCharacters(in: .whitespaces).lowercased()
        let all = HistoryStore.shared.ordered
        rows = query.isEmpty ? all : all.filter { $0.searchHaystack.contains(query) }
        table.reloadData()
        updateFooter()
    }

    private func updateFooter() {
        let store = HistoryStore.shared
        var text = "\(store.items.count) elementi · \(store.pinnedCount) fissati · limite \(store.limit) non fissati"
        if store.privateMode { text += " · modalità privata attiva" }
        countLabel.stringValue = text
        deleteButton.isEnabled = !table.selectedRowIndexes.isEmpty
    }

    private var selectedIDs: Set<UUID> {
        Set(table.selectedRowIndexes.compactMap { rows.indices.contains($0) ? rows[$0].id : nil })
    }

    // MARK: - Azioni

    @objc private func deleteSelected() {
        let ids = selectedIDs
        guard !ids.isEmpty else { return }
        HistoryStore.shared.delete(ids: ids)
        reload()
    }

    @objc private func clearAll() {
        let store = HistoryStore.shared
        let alert = NSAlert()
        alert.messageText = "Cancellare tutta la cronologia?"
        alert.informativeText = store.pinnedCount > 0
            ? "Ci sono \(store.pinnedCount) elementi fissati. Puoi conservarli."
            : "L'operazione non si può annullare."
        alert.addButton(withTitle: "Cancella tutto")
        if store.pinnedCount > 0 { alert.addButton(withTitle: "Mantieni i fissati") }
        alert.addButton(withTitle: "Annulla")

        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            store.clearAll(keepPinned: false)
        } else if store.pinnedCount > 0 && response == .alertSecondButtonReturn {
            store.clearAll(keepPinned: true)
        }
        reload()
    }

    @objc private func togglePinClicked() {
        for id in selectedIDs { HistoryStore.shared.togglePin(id: id) }
        reload()
    }

    @objc private func copyClicked() {
        guard let first = table.selectedRowIndexes.first, rows.indices.contains(first) else { return }
        HistoryStore.shared.place(rows[first])
    }

    // MARK: - NSMenuDelegate (menu contestuale)

    func menuWillOpen(_ menu: NSMenu) {
        menu.removeAllItems()
        let clicked = table.clickedRow
        if clicked >= 0 && !table.selectedRowIndexes.contains(clicked) {
            table.selectRowIndexes(IndexSet(integer: clicked), byExtendingSelection: false)
        }
        guard !table.selectedRowIndexes.isEmpty else { return }
        menu.addItem(withTitle: "Copia negli appunti", action: #selector(copyClicked), keyEquivalent: "")
        menu.addItem(withTitle: "Fissa / rimuovi dai fissati", action: #selector(togglePinClicked), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Elimina", action: #selector(deleteSelected), keyEquivalent: "")
        for item in menu.items { item.target = self }
    }

    // MARK: - NSTableView

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableViewSelectionDidChange(_ notification: Notification) {
        updateFooter()
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard let columnID = tableColumn?.identifier.rawValue, rows.indices.contains(row) else { return nil }
        let item = rows[row]

        let id = NSUserInterfaceItemIdentifier("cell_" + columnID)
        let cell: NSTableCellView
        if let reused = tableView.makeView(withIdentifier: id, owner: self) as? NSTableCellView {
            cell = reused
        } else {
            cell = NSTableCellView()
            cell.identifier = id
            let field = NSTextField(labelWithString: "")
            field.font = .systemFont(ofSize: 11.5)
            field.lineBreakMode = .byTruncatingTail
            field.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(field)
            cell.textField = field
            NSLayoutConstraint.activate([
                field.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 3),
                field.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -3),
                field.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            ])
        }

        switch columnID {
        case "kind":    cell.textField?.stringValue = item.kind.label
        case "preview": cell.textField?.stringValue = item.preview
        case "app":     cell.textField?.stringValue = item.sourceApp ?? "—"
        case "date":    cell.textField?.stringValue = item.createdAt.fullStamp
        case "pin":     cell.textField?.stringValue = item.pinned ? "📌" : ""
        default:        cell.textField?.stringValue = ""
        }
        cell.textField?.textColor = item.ephemeral ? .secondaryLabelColor : .labelColor
        cell.toolTip = item.ephemeral ? "Elemento in modalità privata: non salvato su disco" : item.preview
        return cell
    }

    // MARK: - Ricerca

    func controlTextDidChange(_ obj: Notification) {
        reload()
    }
}
