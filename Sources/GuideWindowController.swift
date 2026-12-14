import AppKit
import WebKit

/// La finestra «Guida», aperta dall'ingranaggio del pannello e dal menu della barra.
///
/// Il testo non sta nel codice: sono i file `Resources/Guide/guide.it.md` e `guide.en.md`, convertiti
/// in HTML da `Markdown` e mostrati in una WKWebView con lo stile del kit (`macos-kit.css`).
/// Entrambe le lingue vengono caricate insieme: il selettore in alto cambia solo quale articolo è
/// visibile, senza ricaricare nulla. La lingua scelta resta in `guideLanguage`.
final class GuideWindowController: NSWindowController, WKScriptMessageHandler, WKNavigationDelegate {

    static let shared = GuideWindowController()

    private var web: WKWebView!

    private static var preferredLanguage: String {
        if let saved = UserDefaults.standard.string(forKey: "guideLanguage"),
           saved == "it" || saved == "en" {
            return saved
        }
        let system = Locale.preferredLanguages.first ?? "en"
        return system.hasPrefix("it") ? "it" : "en"
    }

    init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 620),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.title = "Guida di ClipHistory · ClipHistory Guide"
        window.minSize = NSSize(width: 640, height: 420)
        window.center()
        super.init(window: window)

        let configuration = WKWebViewConfiguration()
        configuration.userContentController.add(self, name: "guide")
        web = WKWebView(frame: window.contentView!.bounds, configuration: configuration)
        web.autoresizingMask = [.width, .height]
        web.navigationDelegate = self
        web.setValue(false, forKey: "drawsBackground")
        window.contentView = web
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non usato") }

    @objc func show() {
        if web.url == nil && !web.isLoading {
            web.loadHTMLString(Self.page(), baseURL: nil)
        }
        NSApp.activate(ignoringOtherApps: true)
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }

    // MARK: - Messaggi dalla pagina

    func userContentController(_ controller: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any],
              let kind = body["kind"] as? String else { return }
        switch kind {
        case "close":
            window?.performClose(nil)
        case "language":
            if let value = body["value"] as? String, value == "it" || value == "en" {
                UserDefaults.standard.set(value, forKey: "guideLanguage")
            }
        default:
            break
        }
    }

    /// I link della guida (solo quelli esterni) si aprono nel browser, non dentro la finestra.
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if action.navigationType == .linkActivated, let url = action.request.url,
           url.scheme == "http" || url.scheme == "https" {
            NSWorkspace.shared.open(url)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    // MARK: - Pagina

    private static func resource(_ name: String) -> String {
        let bundled = Bundle.main.resourceURL?.appendingPathComponent("Guide/\(name)")
        if let url = bundled, let text = try? String(contentsOf: url, encoding: .utf8) {
            return text
        }
        // Ripiego utile allo sviluppo: la guida accanto al sorgente, senza ricostruire il bundle.
        let local = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Resources/Guide/\(name)")
        return (try? String(contentsOf: local, encoding: .utf8)) ?? ""
    }

    static func page() -> String {
        let italian = Markdown.parse(resource("guide.it.md"))
        let english = Markdown.parse(resource("guide.en.md"))
        let language = preferredLanguage
        let css = resource("macos-kit.css")

        return #"""
        <!DOCTYPE html>
        <html lang="\#(language)">
        <head>
        <meta charset="utf-8">
        <meta name="color-scheme" content="light dark">
        <title>ClipHistory</title>
        <style>
        \#(css)
        html, body { height: 100%; margin: 0; }
        body {
          font-family: var(--mk-font); color: var(--mk-label); background: var(--mk-bg);
          display: flex; flex-direction: column; font-size: 13px;
        }
        header.mk-bar {
          display: flex; align-items: center; gap: 10px; padding: 10px 14px;
          border-bottom: 1px solid var(--mk-separator);
          background: var(--mk-glass-fill);
          -webkit-backdrop-filter: var(--mk-glass-blur); backdrop-filter: var(--mk-glass-blur);
          position: sticky; top: 0; z-index: 2;
        }
        header.mk-bar h1 { font-size: 15px; font-weight: 600; margin: 0; flex: 1; }
        header.mk-bar input[type="search"] {
          width: 220px; font: inherit; padding: 5px 10px; border-radius: var(--mk-capsule);
          border: 1px solid var(--mk-separator); background: var(--mk-surface); color: var(--mk-label);
          -webkit-appearance: none;
        }
        header.mk-bar input[type="search"]:focus { outline: none; box-shadow: 0 0 0 3px var(--mk-focus); }
        /* Il kit disegna i segmenti per le icone (32px fissi): qui dentro ci va del testo. */
        header.mk-bar .mk-seg button { width: auto; padding: 0 12px; font: inherit; font-size: 12px; }
        .mk-body { flex: 1; display: grid; grid-template-columns: 230px 1fr; min-height: 0; }
        nav { overflow: auto; padding: 12px 8px; border-right: 1px solid var(--mk-separator); }
        nav ol { list-style: none; margin: 0; padding: 0; }
        nav a {
          display: block; padding: 5px 10px; margin-bottom: 2px; border-radius: var(--mk-radius-s);
          color: var(--mk-label); text-decoration: none; font-size: 12.5px;
        }
        nav a:hover { background: color-mix(in srgb, var(--mk-label) 8%, transparent); }
        nav a[aria-current="true"] { background: var(--mk-accent-fill); color: var(--mk-on-accent); }
        nav li.mk-sub a { padding-left: 22px; font-size: 12px; color: var(--mk-label-2); }
        nav li.mk-sub a[aria-current="true"] { color: var(--mk-on-accent); }
        main { overflow: auto; background: var(--mk-surface); }
        article { padding: 18px 28px 60px; max-width: 760px; }
        article[hidden] { display: none; }
        article section { scroll-margin-top: 14px; }
        article section[hidden] { display: none; }
        h3 { font-size: 17px; margin: 26px 0 8px; }
        article section:first-child h3 { margin-top: 4px; }
        h4 { font-size: 13.5px; margin: 18px 0 6px; color: var(--mk-label); }
        p, li { line-height: 1.55; }
        ul, ol { padding-left: 20px; }
        li { margin: 3px 0; }
        code {
          font-family: var(--mk-mono); font-size: 12px; background: var(--mk-surface-2);
          padding: 1px 5px; border-radius: 5px;
        }
        pre {
          background: var(--mk-surface-2); padding: 10px 12px; border-radius: var(--mk-radius-s);
          overflow: auto; border: 1px solid var(--mk-separator);
        }
        pre code { background: none; padding: 0; font-size: 12px; line-height: 1.5; }
        blockquote {
          margin: 10px 0; padding: 8px 12px; border-left: 3px solid var(--mk-accent-fill);
          background: var(--mk-surface-2); border-radius: 0 var(--mk-radius-s) var(--mk-radius-s) 0;
          color: var(--mk-label-2);
        }
        table { border-collapse: collapse; width: 100%; margin: 10px 0; font-size: 12.5px; }
        th, td { text-align: left; padding: 6px 10px; border-bottom: 1px solid var(--mk-separator); }
        th { font-weight: 600; }
        hr { border: none; border-top: 1px solid var(--mk-separator); margin: 18px 0; }
        kbd {
          font-family: var(--mk-font); font-size: 11.5px; border: 1px solid var(--mk-separator);
          border-bottom-width: 2px; border-radius: 5px; padding: 1px 5px; background: var(--mk-surface-2);
        }
        .mk-empty { padding: 24px 28px; color: var(--mk-label-2); }
        .mk-empty[hidden] { display: none; }
        </style>
        </head>
        <body>
        <header class="mk-bar">
          <h1 id="doc-title"></h1>
          <input type="search" id="q" autocomplete="off">
          <div class="mk-seg" role="radiogroup" aria-label="Lingua / Language">
            <button type="button" role="radio" data-lang="it">Italiano</button>
            <button type="button" role="radio" data-lang="en">English</button>
          </div>
        </header>
        <div class="mk-body">
          <nav><ol id="index"></ol></nav>
          <main>
            <article data-lang="it">\#(italian.body)</article>
            <article data-lang="en">\#(english.body)</article>
            <p class="mk-empty" id="empty" hidden></p>
          </main>
        </div>
        <script>
        const TITLES = { it: \#(jsString(italian.title)), en: \#(jsString(english.title)) };
        const NOTHING = { it: "Nessuna sezione corrisponde alla ricerca.", en: "No section matches your search." };
        const PLACEHOLDER = { it: "Cerca nella guida", en: "Search the guide" };
        let lang = \#(jsString(language));
        const index = document.getElementById("index");
        const search = document.getElementById("q");
        const empty = document.getElementById("empty");
        let observer = null;

        function send(kind, value) {
          try { window.webkit.messageHandlers.guide.postMessage({ kind: kind, value: value }); } catch (e) {}
        }
        function article() { return document.querySelector('article[data-lang="' + lang + '"]'); }

        function buildIndex() {
          index.innerHTML = "";
          const sections = article().querySelectorAll("section");
          sections.forEach(function (section) {
            if (section.hidden) { return; }
            const h3 = section.querySelector("h3");
            if (h3) { index.appendChild(entry(section.id, h3.textContent, false)); }
            section.querySelectorAll("h4").forEach(function (h4) {
              index.appendChild(entry(h4.id, h4.textContent, true));
            });
          });
          watch();
        }
        function entry(id, text, sub) {
          const li = document.createElement("li");
          if (sub) { li.className = "mk-sub"; }
          const a = document.createElement("a");
          a.href = "#" + id;
          a.textContent = text;
          a.addEventListener("click", function (event) {
            event.preventDefault();
            const target = document.getElementById(id);
            if (target) { target.scrollIntoView({ behavior: "smooth", block: "start" }); }
          });
          li.appendChild(a);
          return li;
        }

        /* Evidenzia nell'indice la sezione che si sta leggendo. */
        function watch() {
          if (observer) { observer.disconnect(); }
          observer = new IntersectionObserver(function (entries) {
            entries.forEach(function (item) {
              if (!item.isIntersecting) { return; }
              const id = item.target.id;
              index.querySelectorAll("a").forEach(function (a) {
                a.setAttribute("aria-current", a.getAttribute("href") === "#" + id ? "true" : "false");
              });
            });
          }, { root: document.querySelector("main"), rootMargin: "0px 0px -72% 0px" });
          article().querySelectorAll("section").forEach(function (section) {
            if (!section.hidden) { observer.observe(section); }
          });
        }

        function filter() {
          const needle = search.value.trim().toLowerCase();
          let visible = 0;
          article().querySelectorAll("section").forEach(function (section) {
            const match = needle === "" || section.textContent.toLowerCase().indexOf(needle) !== -1;
            section.hidden = !match;
            if (match) { visible += 1; }
          });
          empty.textContent = NOTHING[lang];
          empty.hidden = visible > 0;
          buildIndex();
        }

        function setLanguage(next, remember) {
          lang = next;
          document.documentElement.lang = next;
          document.getElementById("doc-title").textContent = TITLES[next];
          search.placeholder = PLACEHOLDER[next];
          document.querySelectorAll("article").forEach(function (node) {
            node.hidden = node.dataset.lang !== next;
          });
          document.querySelectorAll(".mk-seg button").forEach(function (button) {
            button.setAttribute("aria-checked", button.dataset.lang === next ? "true" : "false");
          });
          filter();
          document.querySelector("main").scrollTop = 0;
          if (remember) { send("language", next); }
        }

        document.querySelectorAll(".mk-seg button").forEach(function (button) {
          button.addEventListener("click", function () { setLanguage(button.dataset.lang, true); });
        });
        search.addEventListener("input", filter);
        document.addEventListener("keydown", function (event) {
          if (event.key === "Escape") {
            if (search.value !== "") { search.value = ""; filter(); } else { send("close", ""); }
          } else if ((event.metaKey && event.key === "f") || (event.key === "/" && event.target !== search)) {
            event.preventDefault();
            search.focus();
            search.select();
          }
        });
        setLanguage(lang, false);
        </script>
        </body>
        </html>
        """#
    }

    private static func jsString(_ text: String) -> String {
        let escaped = text
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
        return "\"\(escaped)\""
    }
}
