import AppKit

extension Notification.Name {
    static let clipHistoryChanged = Notification.Name("ClipHistoryChanged")
}

final class HistoryStore {
    static let shared = HistoryStore()

    /// Numero massimo di elementi NON fissati conservati.
    let limit = 50

    private(set) var items: [ClipItem] = []

    let dir: URL
    let blobDir: URL
    private let indexURL: URL

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        dir = base.appendingPathComponent("ClipHistory", isDirectory: true)
        blobDir = dir.appendingPathComponent("blobs", isDirectory: true)
        indexURL = dir.appendingPathComponent("history.json")
        try? FileManager.default.createDirectory(at: blobDir, withIntermediateDirectories: true)
        load()
    }

    // MARK: - Modalità privata

    var privateMode: Bool {
        get { UserDefaults.standard.bool(forKey: "privateMode") }
        set {
            UserDefaults.standard.set(newValue, forKey: "privateMode")
            notify()
        }
    }

    // MARK: - Accesso

    /// Ordine di visualizzazione: prima i fissati, poi i più recenti.
    var ordered: [ClipItem] {
        items.filter { $0.pinned } + items.filter { !$0.pinned }
    }

    var pinnedCount: Int { items.filter { $0.pinned }.count }

    func blobURL(_ name: String) -> URL {
        blobDir.appendingPathComponent(name)
    }

    func data(forBlob name: String?) -> Data? {
        guard let name else { return nil }
        return try? Data(contentsOf: blobURL(name))
    }

    func image(for item: ClipItem) -> NSImage? {
        guard let data = data(forBlob: item.imageBlob) else { return nil }
        return NSImage(data: data)
    }

    // MARK: - Modifiche

    func add(_ item: ClipItem) {
        var item = item
        item.ephemeral = privateMode

        if let idx = items.firstIndex(where: { $0.fingerprint == item.fingerprint }) {
            // Già presente: lo riporto in cima e butto i blob appena scritti.
            var existing = items.remove(at: idx)
            existing.createdAt = Date()
            existing.sourceApp = item.sourceApp ?? existing.sourceApp
            items.insert(existing, at: 0)
            removeBlobs(of: item)
        } else {
            items.insert(item, at: 0)
            trim()
        }
        save()
        notify()
    }

    func delete(ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        let going = items.filter { ids.contains($0.id) }
        items.removeAll { ids.contains($0.id) }
        going.forEach(removeBlobs(of:))
        save()
        notify()
    }

    func clearAll(keepPinned: Bool) {
        let going = keepPinned ? items.filter { !$0.pinned } : items
        items = keepPinned ? items.filter { $0.pinned } : []
        going.forEach(removeBlobs(of:))
        save()
        notify()
    }

    func setPinned(_ pinned: Bool, id: UUID) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].pinned = pinned
        if !pinned { trim() }
        save()
        notify()
    }

    func togglePin(id: UUID) {
        guard let item = items.first(where: { $0.id == id }) else { return }
        setPinned(!item.pinned, id: id)
    }

    // MARK: - Pasteboard

    /// Rimette l'elemento negli appunti di sistema.
    func place(_ item: ClipItem, on pb: NSPasteboard = .general) {
        ClipboardMonitor.shared.ignoreNextChange = true
        pb.clearContents()

        switch item.kind {
        case .image:
            if let img = image(for: item) {
                pb.writeObjects([img])
            }
        case .files:
            let urls = (item.filePaths ?? []).map { URL(fileURLWithPath: $0) as NSURL }
            if !urls.isEmpty { pb.writeObjects(urls) }
            if let t = item.plainText { pb.setString(t, forType: .string) }
        case .richText:
            if let d = data(forBlob: item.rtfBlob) { pb.setData(d, forType: .rtf) }
            pb.setString(item.plainText ?? item.preview, forType: .string)
        case .html:
            if let d = data(forBlob: item.htmlBlob) { pb.setData(d, forType: .html) }
            pb.setString(item.plainText ?? item.preview, forType: .string)
        case .text:
            pb.setString(item.plainText ?? item.preview, forType: .string)
        }
    }

    // MARK: - Persistenza

    private func trim() {
        var unpinnedKept = 0
        var kept: [ClipItem] = []
        var dropped: [ClipItem] = []
        for item in items {
            if item.pinned {
                kept.append(item)
                continue
            }
            unpinnedKept += 1
            if unpinnedKept <= limit { kept.append(item) } else { dropped.append(item) }
        }
        items = kept
        dropped.forEach(removeBlobs(of:))
    }

    private func removeBlobs(of item: ClipItem) {
        for name in item.blobNames {
            try? FileManager.default.removeItem(at: blobURL(name))
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: indexURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let decoded = try? decoder.decode([ClipItem].self, from: data) else { return }
        items = decoded
        pruneOrphanBlobs()
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted]
        // Gli elementi effimeri (modalità privata) non finiscono mai su disco.
        let persistable = items.filter { !$0.ephemeral }
        guard let data = try? encoder.encode(persistable) else { return }
        try? data.write(to: indexURL, options: .atomic)
    }

    /// Blob rimasti orfani (es. dopo un arresto improvviso).
    private func pruneOrphanBlobs() {
        let known = Set(items.flatMap { $0.blobNames })
        let onDisk = (try? FileManager.default.contentsOfDirectory(atPath: blobDir.path)) ?? []
        for name in onDisk where !known.contains(name) {
            try? FileManager.default.removeItem(at: blobURL(name))
        }
    }

    private func notify() {
        NotificationCenter.default.post(name: .clipHistoryChanged, object: nil)
    }
}
