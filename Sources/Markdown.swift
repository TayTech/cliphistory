import Foundation

/// Converte in HTML il Markdown usato dalle guide in `Resources/Guide/*.md`.
///
/// Sottoinsieme riconosciuto: titoli `#`…`####`, elenchi puntati e numerati, tabelle con le barre,
/// citazioni `>`, blocchi di codice recintati, righe orizzontali, e in linea `**grassetto**`,
/// `*corsivo*`, `` `codice` `` e `[testo](url)`.
///
/// La struttura segue il modello del kit della skill webapp-to-macos-app: ogni `##` diventa una
/// `<section>` con `<h3>`, ogni `###` un `<h4>`. Da quei titoli il JavaScript della finestra
/// costruisce l'indice cliccabile e la ricerca.
enum Markdown {

    struct Document {
        /// Il primo `#` del file: finisce nell'intestazione della finestra, non nel corpo.
        var title: String
        var body: String
    }

    // MARK: - Blocchi

    static func parse(_ text: String) -> Document {
        var title = ""
        var out = ""
        var sectionOpen = false
        var listKind: String?
        var item: [String] = []
        var paragraph: [String] = []
        var quote: [String] = []
        var codeLines: [String] = []
        var inCode = false

        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")

        func flushParagraph() {
            guard !paragraph.isEmpty else { return }
            out += "<p>" + inline(paragraph.joined(separator: " ")) + "</p>\n"
            paragraph = []
        }
        /// Una voce di elenco può continuare sulla riga sotto, rientrata: si chiude solo quando
        /// comincia la voce seguente o finisce l'elenco.
        func flushItem() {
            guard !item.isEmpty else { return }
            out += "<li>" + inline(item.joined(separator: " ")) + "</li>\n"
            item = []
        }
        func flushList() {
            flushItem()
            guard let kind = listKind else { return }
            out += "</\(kind)>\n"
            listKind = nil
        }
        func flushQuote() {
            guard !quote.isEmpty else { return }
            out += "<blockquote>" + inline(quote.joined(separator: " ")) + "</blockquote>\n"
            quote = []
        }
        func flushAll() { flushParagraph(); flushList(); flushQuote() }


        /// Tutto il corpo sta dentro una sezione: l'indice e la ricerca ragionano per sezioni.
        func ensureSection() {
            guard !sectionOpen else { return }
            out += "<section id=\"start\">\n"
            sectionOpen = true
        }

        var i = 0
        while i < lines.count {
            let raw = lines[i]
            let line = raw.trimmingCharacters(in: .whitespaces)

            // Blocco di codice recintato: dentro non si interpreta nulla.
            if line.hasPrefix("```") {
                if inCode {
                    ensureSection()
                    out += "<pre><code>" + escaped(codeLines.joined(separator: "\n")) + "</code></pre>\n"
                    codeLines = []
                    inCode = false
                } else {
                    flushAll()
                    inCode = true
                }
                i += 1
                continue
            }
            if inCode {
                codeLines.append(raw)
                i += 1
                continue
            }

            if line.isEmpty {
                flushAll()
                i += 1
                continue
            }

            if line.hasPrefix("#") {
                flushAll()
                let level = line.prefix(while: { $0 == "#" }).count
                let heading = String(line.dropFirst(level)).trimmingCharacters(in: .whitespaces)
                if level == 1 {
                    title = heading
                } else if level == 2 {
                    if sectionOpen { out += "</section>\n" }
                    out += "<section id=\"\(slug(heading))\">\n<h3>\(inline(heading))</h3>\n"
                    sectionOpen = true
                } else {
                    ensureSection()
                    out += "<h4 id=\"\(slug(heading))\">\(inline(heading))</h4>\n"
                }
                i += 1
                continue
            }

            if line == "---" || line == "***" || line == "___" {
                flushAll()
                ensureSection()
                out += "<hr>\n"
                i += 1
                continue
            }

            // Tabella: riga di intestazione seguita da una riga di soli trattini, barre e due punti.
            if line.contains("|"), i + 1 < lines.count, isTableRule(lines[i + 1]) {
                flushAll()
                ensureSection()
                let header = cells(line)
                var rows: [[String]] = []
                var j = i + 2
                while j < lines.count {
                    let row = lines[j].trimmingCharacters(in: .whitespaces)
                    if row.isEmpty || !row.contains("|") { break }
                    rows.append(cells(row))
                    j += 1
                }
                out += "<table>\n<thead><tr>"
                for cell in header { out += "<th>\(inline(cell))</th>" }
                out += "</tr></thead>\n<tbody>\n"
                for row in rows {
                    out += "<tr>"
                    for column in 0..<header.count {
                        out += "<td>\(inline(column < row.count ? row[column] : ""))</td>"
                    }
                    out += "</tr>\n"
                }
                out += "</tbody>\n</table>\n"
                i = j
                continue
            }

            if line.hasPrefix("- ") || line.hasPrefix("* ") {
                flushParagraph(); flushQuote(); flushItem()
                if listKind != "ul" { flushList(); ensureSection(); out += "<ul>\n"; listKind = "ul" }
                item = [String(line.dropFirst(2))]
                i += 1
                continue
            }

            if let dot = orderedMarker(line) {
                flushParagraph(); flushQuote(); flushItem()
                if listKind != "ol" { flushList(); ensureSection(); out += "<ol>\n"; listKind = "ol" }
                item = [String(line.dropFirst(dot))]
                i += 1
                continue
            }

            if !item.isEmpty, let first = raw.first, first == " " || first == "\t" {
                item.append(line)
                i += 1
                continue
            }

            if line.hasPrefix("> ") || line == ">" {
                flushParagraph(); flushList()
                quote.append(String(line.dropFirst(line.count > 1 ? 2 : 1)))
                i += 1
                continue
            }

            flushList(); flushQuote()
            ensureSection()
            paragraph.append(line)
            i += 1
        }

        flushAll()
        if inCode, !codeLines.isEmpty {
            out += "<pre><code>" + escaped(codeLines.joined(separator: "\n")) + "</code></pre>\n"
        }
        if sectionOpen { out += "</section>\n" }
        return Document(title: title, body: out)
    }

    private static func isTableRule(_ raw: String) -> Bool {
        let line = raw.trimmingCharacters(in: .whitespaces)
        guard line.contains("-"), line.contains("|") else { return false }
        return line.allSatisfy { $0 == "-" || $0 == "|" || $0 == ":" || $0 == " " }
    }

    private static func cells(_ line: String) -> [String] {
        var parts = line.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
        if parts.first == "" { parts.removeFirst() }
        if parts.last == "" { parts.removeLast() }
        return parts
    }

    /// Lunghezza del marcatore `1. ` se la riga è una voce numerata, altrimenti nil.
    private static func orderedMarker(_ line: String) -> Int? {
        var digits = 0
        for character in line {
            if character.isNumber { digits += 1 } else { break }
        }
        guard digits > 0 else { return nil }
        let rest = line.dropFirst(digits)
        guard rest.hasPrefix(". ") else { return nil }
        return digits + 2
    }

    // MARK: - In linea

    /// Il codice in linea viene messo da parte prima delle altre sostituzioni: dentro `` `*.swift` ``
    /// l'asterisco non deve diventare un corsivo.
    static func inline(_ text: String) -> String {
        var work = escaped(text)
        var kept: [String] = []
        work = replace(work, pattern: "`([^`]+)`") { groups in
            kept.append("<code>\(groups[0])</code>")
            return "\u{E000}\(kept.count - 1)\u{E001}"
        }
        work = replace(work, pattern: "\\[([^\\]]+)\\]\\(([^)\\s]+)\\)") { groups in
            "<a href=\"\(groups[1])\">\(groups[0])</a>"
        }
        work = replace(work, pattern: "\\*\\*([^*]+)\\*\\*") { groups in "<strong>\(groups[0])</strong>" }
        work = replace(work, pattern: "(?<![*\\w])\\*([^*]+)\\*(?![*\\w])") { groups in "<em>\(groups[0])</em>" }
        for (index, html) in kept.enumerated() {
            work = work.replacingOccurrences(of: "\u{E000}\(index)\u{E001}", with: html)
        }
        return work
    }

    static func escaped(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    static func slug(_ text: String) -> String {
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive],
                                 locale: Locale(identifier: "en_US")).lowercased()
        var out = ""
        var lastWasDash = false
        for character in folded {
            if character.isLetter || character.isNumber {
                out.append(character)
                lastWasDash = false
            } else if !lastWasDash {
                out.append("-")
                lastWasDash = true
            }
        }
        return out.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
    }

    private static func replace(_ text: String, pattern: String,
                                _ build: ([String]) -> String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let source = text as NSString
        var out = ""
        var cursor = 0
        for match in regex.matches(in: text, range: NSRange(location: 0, length: source.length)) {
            out += source.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            var groups: [String] = []
            for group in 1..<match.numberOfRanges {
                let range = match.range(at: group)
                groups.append(range.location == NSNotFound ? "" : source.substring(with: range))
            }
            out += build(groups)
            cursor = match.range.location + match.range.length
        }
        out += source.substring(from: cursor)
        return out
    }
}
