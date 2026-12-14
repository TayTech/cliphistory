import AppKit
import ApplicationServices

enum Paster {
    static var isTrusted: Bool { AXIsProcessTrusted() }

    /// Chiede il permesso mostrando il pannello di sistema e aggiungendo l'app all'elenco.
    static func requestTrust() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Simula ⌘V nell'app in primo piano.
    static func paste() {
        let vKey: CGKeyCode = 0x09
        guard let src = CGEventSource(stateID: .combinedSessionState) else { return }
        src.setLocalEventsFilterDuringSuppressionState(
            [.permitLocalMouseEvents, .permitLocalKeyboardEvents], state: .eventSuppressionStateSuppressionInterval)

        let down = CGEvent(keyboardEventSource: src, virtualKey: vKey, keyDown: true)
        let up = CGEvent(keyboardEventSource: src, virtualKey: vKey, keyDown: false)
        down?.flags = .maskCommand
        up?.flags = .maskCommand
        down?.post(tap: .cgAnnotatedSessionEventTap)
        up?.post(tap: .cgAnnotatedSessionEventTap)
    }

    static func explainMissingPermission() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Serve il permesso Accessibilità"
        alert.informativeText = """
        L'elemento è negli appunti: puoi incollarlo subito con ⌘V.

        Per far incollare ClipHistory al posto tuo premendo Invio, autorizzalo in \
        Impostazioni di Sistema → Privacy e sicurezza → Accessibilità.
        """
        alert.addButton(withTitle: "Apri le impostazioni")
        alert.addButton(withTitle: "Più tardi")
        if alert.runModal() == .alertFirstButtonReturn {
            requestTrust()
            openAccessibilitySettings()
        }
    }
}
