import AppKit
import ServiceManagement

enum LoginItem {
    static var isEnabled: Bool {
        if #available(macOS 13.0, *) {
            return SMAppService.mainApp.status == .enabled
        }
        return false
    }

    static func toggle() {
        guard #available(macOS 13.0, *) else { return }
        do {
            if isEnabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.messageText = "Non è stato possibile cambiare l'avvio al login"
            alert.informativeText = """
            \(error.localizedDescription)

            Di solito succede quando l'app non si trova in /Applications. \
            Spostala lì e riprova.
            """
            alert.runModal()
        }
    }
}

enum MenuBuilder {
    static func settingsMenu(includeOpenItem: Bool) -> NSMenu {
        let menu = NSMenu()
        let target = PanelController.shared

        if includeOpenItem {
            let open = NSMenuItem(title: "Apri cronologia", action: #selector(PanelController.showPanel), keyEquivalent: "v")
            open.keyEquivalentModifierMask = [.command, .shift]
            menu.addItem(open)
        }

        menu.addItem(NSMenuItem(title: "Gestisci cronologia…",
                                action: #selector(PanelController.openManageWindow), keyEquivalent: ""))

        let guide = NSMenuItem(title: "Guida all'uso…",
                               action: #selector(PanelController.openGuide), keyEquivalent: "?")
        guide.keyEquivalentModifierMask = [.command]
        guide.toolTip = "Come funziona ClipHistory, in italiano e in inglese."
        menu.addItem(guide)

        menu.addItem(.separator())

        let privateItem = NSMenuItem(title: "Modalità privata",
                                     action: #selector(PanelController.togglePrivateMode), keyEquivalent: "")
        privateItem.state = HistoryStore.shared.privateMode ? .on : .off
        privateItem.toolTip = "Finché è attiva, le copie restano solo in memoria e non vengono scritte su disco."
        menu.addItem(privateItem)

        let login = NSMenuItem(title: "Avvia al login",
                               action: #selector(PanelController.toggleLoginItem), keyEquivalent: "")
        login.state = LoginItem.isEnabled ? .on : .off
        menu.addItem(login)

        menu.addItem(.separator())

        if !Paster.isTrusted {
            let ax = NSMenuItem(title: "Concedi il permesso Accessibilità…",
                                action: #selector(PanelController.requestAccessibility), keyEquivalent: "")
            menu.addItem(ax)
        }

        let info = NSMenuItem(title: "Scorciatoia: \(HotKeyManager.shared.describedShortcut)",
                              action: nil, keyEquivalent: "")
        info.isEnabled = false
        menu.addItem(info)

        let count = NSMenuItem(title: "\(HistoryStore.shared.items.count) elementi · \(HistoryStore.shared.pinnedCount) fissati",
                               action: nil, keyEquivalent: "")
        count.isEnabled = false
        menu.addItem(count)

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Esci da ClipHistory",
                                action: #selector(PanelController.quit), keyEquivalent: "q"))

        for item in menu.items where item.action != nil {
            item.target = target
        }
        return menu
    }
}
