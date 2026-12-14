import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "doc.on.clipboard",
                                          accessibilityDescription: "ClipHistory")
        statusItem.button?.toolTip = "ClipHistory — \(HotKeyManager.shared.describedShortcut)"

        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        ClipboardMonitor.shared.start()

        HotKeyManager.shared.onPressed = {
            PanelController.shared.toggle()
        }
        let hotKeyOK = HotKeyManager.shared.register()
        // Diagnostica leggibile da fuori: defaults read com.tradingfarm.cliphistory hotKeyRegistered
        UserDefaults.standard.set(hotKeyOK, forKey: "hotKeyRegistered")
        if !hotKeyOK {
            reportHotKeyFailure()
        }

        if !Paster.isTrusted && !UserDefaults.standard.bool(forKey: "didExplainAccessibility") {
            UserDefaults.standard.set(true, forKey: "didExplainAccessibility")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                self.explainFirstRun()
            }
        }
    }

    /// Riaprire l'app (doppio clic in /Applications, `open -a ClipHistory`) mostra il pannello.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        PanelController.shared.show()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        HotKeyManager.shared.unregister()
    }

    // Il menu della barra viene ricostruito a ogni apertura, così gli stati sono aggiornati.
    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === statusItem.menu else { return }
        menu.removeAllItems()
        let fresh = MenuBuilder.settingsMenu(includeOpenItem: true)
        for item in fresh.items {
            fresh.removeItem(item)
            menu.addItem(item)
        }
    }

    private func explainFirstRun() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "ClipHistory è attivo"
        alert.informativeText = """
        Premi \(HotKeyManager.shared.describedShortcut) per aprire la cronologia degli appunti.

        Per far incollare ClipHistory al posto tuo quando premi Invio serve il permesso \
        Accessibilità. Senza, l'elemento scelto finisce comunque negli appunti e lo incolli con ⌘V.
        """
        alert.addButton(withTitle: "Concedi il permesso")
        alert.addButton(withTitle: "Più tardi")
        if alert.runModal() == .alertFirstButtonReturn {
            Paster.requestTrust()
            Paster.openAccessibilitySettings()
        }
    }

    private func reportHotKeyFailure() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Scorciatoia non registrata"
        alert.informativeText = """
        \(HotKeyManager.shared.describedShortcut) è già occupata da un'altra app.

        ClipHistory funziona lo stesso dall'icona nella barra dei menu. Per cambiare scorciatoia \
        vedi il README del progetto.
        """
        alert.runModal()
    }
}
