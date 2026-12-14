import AppKit
import CryptoKit

enum ClipKind: String, Codable {
    case text, richText, html, image, files

    var symbolName: String {
        switch self {
        case .text:     return "text.alignleft"
        case .richText: return "textformat"
        case .html:     return "chevron.left.forwardslash.chevron.right"
        case .image:    return "photo"
        case .files:    return "doc.on.doc"
        }
    }

    var label: String {
        switch self {
        case .text:     return "Testo"
        case .richText: return "Formattato"
        case .html:     return "HTML"
        case .image:    return "Immagine"
        case .files:    return "File"
        }
    }
}

struct ClipItem: Codable {
    var id = UUID()
    var kind: ClipKind
    var preview: String
    var plainText: String? = nil
    var rtfBlob: String? = nil
    var htmlBlob: String? = nil
    var imageBlob: String? = nil
    var filePaths: [String]? = nil
    var pinned = false
    var createdAt = Date()
    var sourceApp: String? = nil
    var fingerprint: String
    /// Catturato in modalità privata: resta in RAM, non viene mai scritto su disco.
    var ephemeral = false

    private enum CodingKeys: String, CodingKey {
        case id, kind, preview, plainText, rtfBlob, htmlBlob, imageBlob
        case filePaths, pinned, createdAt, sourceApp, fingerprint
    }

    var blobNames: [String] {
        [rtfBlob, htmlBlob, imageBlob].compactMap { $0 }
    }

    /// Testo su cui lavora la ricerca.
    var searchHaystack: String {
        var parts = [preview, kind.label]
        if let t = plainText { parts.append(t) }
        if let a = sourceApp { parts.append(a) }
        if let f = filePaths { parts.append(contentsOf: f) }
        return parts.joined(separator: " ").lowercased()
    }

    static func fingerprint(_ chunks: [Data]) -> String {
        var hasher = SHA256()
        for chunk in chunks { hasher.update(data: chunk) }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func fingerprint(_ text: String) -> String {
        fingerprint([Data(text.utf8)])
    }
}

extension NSImage {
    func pngData() -> Data? {
        guard let tiff = tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .png, properties: [:])
    }
}

extension Date {
    var shortStamp: String {
        let cal = Calendar.current
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "it_IT")
        if cal.isDateInToday(self) {
            fmt.dateFormat = "HH:mm"
        } else if cal.isDateInYesterday(self) {
            return "ieri " + { let f = DateFormatter(); f.dateFormat = "HH:mm"; return f.string(from: self) }()
        } else {
            fmt.dateFormat = "d MMM HH:mm"
        }
        return fmt.string(from: self)
    }

    var fullStamp: String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "it_IT")
        fmt.dateFormat = "d MMM yyyy, HH:mm"
        return fmt.string(from: self)
    }
}
