import AppKit

final class ClipRowView: NSTableCellView {
    private let icon = NSImageView()
    private let title = NSTextField(labelWithString: "")
    private let subtitle = NSTextField(labelWithString: "")
    private let pin = NSImageView()

    init(identifier: NSUserInterfaceItemIdentifier) {
        super.init(frame: .zero)
        self.identifier = identifier

        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.contentTintColor = .secondaryLabelColor
        icon.wantsLayer = true
        icon.layer?.cornerRadius = 3
        icon.layer?.masksToBounds = true

        title.font = .systemFont(ofSize: 13)
        title.lineBreakMode = .byTruncatingTail
        title.maximumNumberOfLines = 1
        title.cell?.usesSingleLineMode = true

        subtitle.font = .systemFont(ofSize: 10.5)
        subtitle.textColor = .secondaryLabelColor
        subtitle.lineBreakMode = .byTruncatingTail
        subtitle.maximumNumberOfLines = 1

        pin.image = NSImage(systemSymbolName: "pin.fill", accessibilityDescription: "Fissato")
        pin.contentTintColor = .controlAccentColor
        pin.isHidden = true

        for v in [icon, title, subtitle, pin] {
            v.translatesAutoresizingMaskIntoConstraints = false
            addSubview(v)
        }
        self.textField = title

        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 24),
            icon.heightAnchor.constraint(equalToConstant: 24),

            pin.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            pin.centerYAnchor.constraint(equalTo: centerYAnchor),
            pin.widthAnchor.constraint(equalToConstant: 11),
            pin.heightAnchor.constraint(equalToConstant: 11),

            title.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 10),
            title.trailingAnchor.constraint(equalTo: pin.leadingAnchor, constant: -8),
            title.topAnchor.constraint(equalTo: topAnchor, constant: 7),

            subtitle.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            subtitle.trailingAnchor.constraint(equalTo: title.trailingAnchor),
            subtitle.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 2),
        ])
    }

    required init?(coder: NSCoder) { fatalError("non supportato") }

    func configure(with item: ClipItem) {
        title.stringValue = item.preview.isEmpty ? "(vuoto)" : item.preview

        var bits: [String] = [item.kind.label]
        if let app = item.sourceApp { bits.append(app) }
        bits.append(item.createdAt.shortStamp)
        if item.ephemeral { bits.append("privato") }
        subtitle.stringValue = bits.joined(separator: " · ")

        pin.isHidden = !item.pinned

        if item.kind == .image, let thumb = HistoryStore.shared.image(for: item) {
            icon.image = thumb
            icon.contentTintColor = nil
        } else {
            icon.image = NSImage(systemSymbolName: item.kind.symbolName, accessibilityDescription: item.kind.label)
            icon.contentTintColor = .secondaryLabelColor
        }
    }

    override var backgroundStyle: NSView.BackgroundStyle {
        didSet {
            let emphasised = backgroundStyle == .emphasized
            subtitle.textColor = emphasised ? .selectedMenuItemTextColor.withAlphaComponent(0.75) : .secondaryLabelColor
            if icon.contentTintColor != nil {
                icon.contentTintColor = emphasised ? .selectedMenuItemTextColor : .secondaryLabelColor
            }
            pin.contentTintColor = emphasised ? .selectedMenuItemTextColor : .controlAccentColor
        }
    }
}
