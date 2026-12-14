import AppKit

final class ClipPanel: NSPanel {
    var onCommandP: (() -> Void)?
    var onCommandDelete: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if mods == .command {
            if event.charactersIgnoringModifiers?.lowercased() == "p" {
                onCommandP?()
                return true
            }
            if event.keyCode == 51 { // backspace
                onCommandDelete?()
                return true
            }
        }
        return super.performKeyEquivalent(with: event)
    }
}

final class PanelController: NSObject, NSTableViewDataSource, NSTableViewDelegate,
                             NSSearchFieldDelegate, NSWindowDelegate, NSMenuDelegate {
    static let shared = PanelController()

    private var panel: ClipPanel!
    private var table: NSTableView!
    private var search: NSSearchField!
    private var emptyLabel: NSTextField!
    private var hint: NSTextField!
    private var gear: NSButton!

    private var rows: [ClipItem] = []
    private var previousApp: NSRunningApplication?
    private var menuIsOpen = false

    override init() {
        super.init()
        build()
        NotificationCenter.default.addObserver(self, selector: #selector(historyChanged),
                                              name: .clipHistoryChanged, object: nil)
    }

    // MARK: - Costruzione interfaccia

    private func build() {
        let size = NSSize(width: 480, height: 440)
        panel = ClipPanel(contentRect: NSRect(origin: .zero, size: size),
                          styleMask: [.nonactivatingPanel, .titled, .fullSizeContentView, .closable],
                          backing: .buffered, defer: false)
        panel.titlebarAppearsTransparent = true
        panel.titleVisibility = .hidden
        panel.isMovableByWindowBackground = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isFloatingPanel = true
        panel.becomesKeyOnlyIfNeeded = false
        panel.worksWhenModal = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.delegate = self
        panel.isReleasedWhenClosed = false
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            panel.standardWindowButton(button)?.isHidden = true
        }
        panel.onCommandP = { [weak self] in self?.togglePinSelected() }
        panel.onCommandDelete = { [weak self] in self?.deleteSelected() }

        let content = NSView()
        panel.contentView = content

        search = NSSearchField()
        search.placeholderString = "Cerca negli appunti…"
        search.delegate = self
        search.focusRingType = .none
        search.sendsWholeSearchString = false
        search.sendsSearchStringImmediately = true

        gear = NSButton()
        gear.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: "Impostazioni")
        gear.isBordered = false
        gear.bezelStyle = .regularSquare
        gear.target = self
        gear.action = #selector(openGearMenu)
        gear.toolTip = "Impostazioni"

        table = NSTableView()
        table.headerView = nil
        table.rowHeight = 48
        table.style = .inset
        table.backgroundColor = .clear
        table.selectionHighlightStyle = .regular
        table.allowsEmptySelection = true
        table.allowsMultipleSelection = false
        table.intercellSpacing = NSSize(width: 0, height: 2)
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("main"))
        column.resizingMask = .autoresizingMask
        table.addTableColumn(column)
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.doubleAction = #selector(pasteSelected)

        let rowMenu = NSMenu()
        rowMenu.delegate = self
        table.menu = rowMenu

        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.automaticallyAdjustsContentInsets = false

        emptyLabel = NSTextField(labelWithString: "Nessun elemento.\nCopia qualcosa e ricompare qui.")
        emptyLabel.alignment = .center
        emptyLabel.textColor = .tertiaryLabelColor
        emptyLabel.font = .systemFont(ofSize: 12)
        emptyLabel.maximumNumberOfLines = 2

        hint = NSTextField(labelWithString: "")
        hint.font = .systemFont(ofSize: 10)
        hint.textColor = .tertiaryLabelColor

        for v in [search, gear, scroll, emptyLabel, hint] as [NSView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(v)
        }

        NSLayoutConstraint.activate([
            search.topAnchor.constraint(equalTo: content.topAnchor, constant: 10),
            search.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 12),
            search.trailingAnchor.constraint(equalTo: gear.leadingAnchor, constant: -6),

            gear.centerYAnchor.constraint(equalTo: search.centerYAnchor),
            gear.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),
            gear.widthAnchor.constraint(equalToConstant: 24),
            gear.heightAnchor.constraint(equalToConstant: 24),

            scroll.topAnchor.constraint(equalTo: search.bottomAnchor, constant: 8),
            scroll.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 6),
            scroll.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -6),
            scroll.bottomAnchor.constraint(equalTo: hint.topAnchor, constant: -6),

            emptyLabel.centerXAnchor.constraint(equalTo: scroll.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: scroll.centerYAnchor),

            hint.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 14),
            hint.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -14),
            hint.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -8),
        ])
    }

    // MARK: - Mostra / nascondi

    var isVisible: Bool { panel.isVisible }

    func toggle() {
        if panel.isVisible { hide() } else { show() }
    }

    func show() {
        previousApp = NSWorkspace.shared.frontmostApplication
        search.stringValue = ""
        reload()
        position()
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(search)
        selectRow(0)
    }

    func hide() {
        panel.orderOut(nil)
    }

    private func position() {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return }
        let size = panel.frame.size
        let origin = NSPoint(x: visible.midX - size.width / 2,
                             y: visible.midY - size.height / 2 + visible.height * 0.08)
        panel.setFrameOrigin(origin)
    }

    func windowDidResignKey(_ notification: Notification) {
        guard !menuIsOpen else { return }
        hide()
    }

    // MARK: - Dati

    @objc private func historyChanged() {
        if panel.isVisible { reload() }
    }

    private func reload() {
        let query = search.stringValue.trimmingCharacters(in: .whitespaces).lowercased()
        let all = HistoryStore.shared.ordered
        rows = query.isEmpty ? all : all.filter { $0.searchHaystack.contains(query) }

        let previous = table.selectedRow
        table.reloadData()
        emptyLabel.isHidden = !rows.isEmpty
        emptyLabel.stringValue = HistoryStore.shared.items.isEmpty
            ? "Nessun elemento.\nCopia qualcosa e ricompare qui."
            : "Nessun risultato per la ricerca."

        if !rows.isEmpty {
            selectRow(min(max(previous, 0), rows.count - 1))
        }
        updateHint()
    }

    private func updateHint() {
        var bits = ["↩ incolla", "⌘P fissa", "⌫ elimina", "esc chiudi"]
        if HistoryStore.shared.privateMode { bits.insert("🕶 modalità privata", at: 0) }
        if !Paster.isTrusted { bits.insert("⚠︎ senza permesso Accessibilità: ↩ copia soltanto", at: 0) }
        hint.stringValue = bits.joined(separator: "   ")
    }

    private func selectRow(_ index: Int) {
        guard index >= 0, index < rows.count else { return }
        table.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
        table.scrollRowToVisible(index)
    }

    private var selectedItem: ClipItem? {
        let row = table.selectedRow
        guard row >= 0, row < rows.count else { return nil }
        return rows[row]
    }

    // MARK: - Azioni

    @objc func pasteSelected() {
        guard let item = selectedItem else { return }
        HistoryStore.shared.place(item)
        hide()

        guard Paster.isTrusted else {
            Paster.explainMissingPermission()
            return
        }
        if #available(macOS 14.0, *) {
            previousApp?.activate()
        } else {
            previousApp?.activate(options: [.activateIgnoringOtherApps])
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            Paster.paste()
        }
    }

    @objc func showPanel() {
        show()
    }

    @objc func copySelected() {
        guard let item = selectedItem else { return }
        HistoryStore.shared.place(item)
        hide()
    }

    @objc func togglePinSelected() {
        guard let item = selectedItem else { return }
        HistoryStore.shared.togglePin(id: item.id)
        reload()
    }

    @objc func deleteSelected() {
        guard let item = selectedItem else { return }
        let row = table.selectedRow
        HistoryStore.shared.delete(ids: [item.id])
        reload()
        selectRow(min(row, rows.count - 1))
    }

    @objc private func openGearMenu() {
        let menu = MenuBuilder.settingsMenu(includeOpenItem: false)
        menu.delegate = self
        let point = NSPoint(x: 0, y: gear.bounds.height + 4)
        menu.popUp(positioning: nil as NSMenuItem?, at: point, in: gear)
    }

    // MARK: - Voci di menu condivise

    @objc func togglePrivateMode() {
        HistoryStore.shared.privateMode.toggle()
        updateHint()
    }

    @objc func openManageWindow() {
        hide()
        ManageWindowController.shared.showWindow()
    }

    @objc func openGuide() {
        hide()
        GuideWindowController.shared.show()
    }

    @objc func toggleLoginItem() {
        LoginItem.toggle()
    }

    @objc func requestAccessibility() {
        Paster.requestTrust()
        Paster.openAccessibilitySettings()
    }

    @objc func quit() {
        NSApp.terminate(nil)
    }

    // MARK: - NSMenuDelegate

    func menuWillOpen(_ menu: NSMenu) {
        menuIsOpen = true
        guard menu === table.menu else { return }
        menu.removeAllItems()
        let row = table.clickedRow
        guard row >= 0, row < rows.count else { return }
        table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        let item = rows[row]
        menu.addItem(withTitle: "Incolla", action: #selector(pasteSelected), keyEquivalent: "")
        menu.addItem(withTitle: "Copia negli appunti", action: #selector(copySelected), keyEquivalent: "")
        menu.addItem(withTitle: item.pinned ? "Rimuovi dai fissati" : "Fissa in cima",
                     action: #selector(togglePinSelected), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Elimina", action: #selector(deleteSelected), keyEquivalent: "")
        for mi in menu.items { mi.target = self }
    }

    func menuDidClose(_ menu: NSMenu) {
        menuIsOpen = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            guard let self else { return }
            if self.panel.isVisible && !self.panel.isKeyWindow && !self.menuIsOpen {
                self.panel.makeKey()
            }
        }
    }

    // MARK: - NSTableView

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let id = NSUserInterfaceItemIdentifier("clipRow")
        let view = tableView.makeView(withIdentifier: id, owner: self) as? ClipRowView
            ?? ClipRowView(identifier: id)
        view.configure(with: rows[row])
        return view
    }

    // MARK: - Campo di ricerca

    func controlTextDidChange(_ obj: Notification) {
        reload()
        selectRow(0)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        switch commandSelector {
        case #selector(NSResponder.moveDown(_:)):
            selectRow(min(table.selectedRow + 1, rows.count - 1))
            return true
        case #selector(NSResponder.moveUp(_:)):
            selectRow(max(table.selectedRow - 1, 0))
            return true
        case #selector(NSResponder.insertNewline(_:)):
            pasteSelected()
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            if search.stringValue.isEmpty {
                hide()
            } else {
                search.stringValue = ""
                reload()
                selectRow(0)
            }
            return true
        case #selector(NSResponder.deleteBackward(_:)):
            if search.stringValue.isEmpty {
                deleteSelected()
                return true
            }
            return false
        default:
            return false
        }
    }
}
