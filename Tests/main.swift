import AppKit
import WebKit

// Harness di collaudo: apre il pannello vero e ne salva un PNG, per controllare
// il layout senza dover guardare lo schermo. Non fa parte dell'app.
let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : NSTemporaryDirectory()

let app = NSApplication.shared
app.setActivationPolicy(.accessory)

// `--guide-check`: apre davvero la finestra della guida e interroga la pagina caricata.
if CommandLine.arguments.contains("--guide-check") {
    print("bundle risorse: \(Bundle.main.resourceURL?.path ?? "(nessuno)")")
    let menu = MenuBuilder.settingsMenu(includeOpenItem: true)
    if let voice = menu.items.first(where: { $0.title.hasPrefix("Guida") }) {
        let ok = (voice.target as AnyObject).responds(to: voice.action)
        print("voce menu: \(voice.title) · scorciatoia=\(voice.keyEquivalent) · bersaglio risponde=\(ok)")
    } else {
        print("voce menu: NON TROVATA")
    }
    GuideWindowController.shared.show()
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
        guard let window = NSApp.windows.first(where: { $0.contentView is WKWebView }),
              let web = window.contentView as? WKWebView else {
            print("finestra guida: NON TROVATA"); exit(1)
        }
        print("finestra guida: \(window.title) · \(Int(window.frame.width))x\(Int(window.frame.height))")
        let script = """
        [document.getElementById("doc-title").textContent,
         document.documentElement.lang,
         document.querySelectorAll('article:not([hidden]) section').length,
         document.querySelectorAll('article[data-lang="en"] section').length,
         document.querySelectorAll('#index a').length,
         document.body.innerText.indexOf("nspasteboard") > 0].join(" | ")
        """
        web.evaluateJavaScript(script) { value, error in
            print("pagina: \(value.map { "\($0)" } ?? "errore \(error?.localizedDescription ?? "")")")
            exit(0)
        }
    }
    app.run()
}

// `--guide-html <file>`: scrive la pagina della guida su file, per controllarla in un browser.
if CommandLine.arguments.contains("--guide-html") {
    let target = outDir == NSTemporaryDirectory() ? NSTemporaryDirectory() + "guida.html" : outDir
    try! GuideWindowController.page().write(toFile: target, atomically: true, encoding: .utf8)
    print("guida scritta: \(target)")
    exit(0)
}

func describe(_ view: NSView, depth: Int = 0) {
    let pad = String(repeating: "  ", count: depth)
    var label = String(describing: type(of: view))
    if let tf = view as? NSTextField {
        label += " testo=\(tf.stringValue.isEmpty ? "(vuoto)" : tf.stringValue)"
        if let ph = tf.placeholderString, tf.stringValue.isEmpty { label += " placeholder=\(ph)" }
    }
    if let b = view as? NSButton {
        label += " titolo=\(b.title) immagine=\(b.image?.name() ?? b.image.map { _ in "sì" } ?? "no")"
    }
    if let t = view as? NSTableView {
        label += " righe=\(t.numberOfRows) altezzaRiga=\(t.rowHeight) visibili=\(t.rows(in: t.visibleRect).length)"
    }
    if let c = view as? NSClipView {
        label += " documentVisibleRect=\(NSStringFromRect(c.documentVisibleRect))"
    }
    let f = view.frame
    print("\(pad)\(label) frame=(\(Int(f.minX)),\(Int(f.minY)) \(Int(f.width))×\(Int(f.height))) hidden=\(view.isHidden)")
    for sub in view.subviews { describe(sub, depth: depth + 1) }
}

func dump(_ view: NSView, to name: String) {
    view.layoutSubtreeIfNeeded()
    guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
        print("niente rep per \(name)"); return
    }
    view.cacheDisplay(in: view.bounds, to: rep)
    guard let data = rep.representation(using: .png, properties: [:]) else {
        print("niente png per \(name)"); return
    }
    let url = URL(fileURLWithPath: outDir).appendingPathComponent(name)
    try? data.write(to: url)
    print("salvato \(url.path) — \(Int(view.bounds.width))×\(Int(view.bounds.height))")
}

DispatchQueue.main.async {
    PanelController.shared.show()
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
        if let panel = NSApp.windows.first(where: { $0 is ClipPanel }), let v = panel.contentView {
            dump(v, to: "pannello.png")
            print("--- gerarchia pannello ---")
            v.layoutSubtreeIfNeeded()
            describe(v)
        } else {
            print("pannello non trovato")
        }
        ManageWindowController.shared.showWindow()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            if let win = NSApp.windows.first(where: { $0.title == "Cronologia appunti" }), let v = win.contentView {
                dump(v, to: "gestione.png")
            } else {
                print("finestra gestione non trovata")
            }
            exit(0)
        }
    }
}
app.run()
