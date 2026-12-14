// Disegna l'icona di ClipHistory e scrive le PNG di un .iconset.
// Si compila da solo, senza Xcode:
//   swiftc -O Tools/MakeIcon.swift -o build/makeicon && build/makeicon <cartella.iconset>
// Tutto il disegno è in uno spazio di 1024x1024 e viene scalato a ogni misura,
// così anche l'icona da 16 px è nitida invece di essere un 1024 rimpicciolito.

import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// MARK: - Colori

private func rgb(_ r: Int, _ g: Int, _ b: Int, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: a)
}

private enum Palette {
    static let top       = rgb(108, 158, 255)   // alto della sfondo
    static let bottom    = rgb(42,  72,  188)   // basso dello sfondo
    static let cardBack  = rgb(176, 199, 250)   // foglio più lontano
    static let cardMid   = rgb(214, 228, 255)   // foglio di mezzo
    static let cardFront = rgb(255, 255, 255)   // foglio in primo piano
    static let clip      = rgb(42,  72,  188)   // la molletta
    static let line      = rgb(120, 141, 190)   // le righe di testo
}

// MARK: - Forme

/// La forma dell'icona non è un rettangolo con gli angoli tondi ma una superellisse:
/// è quella che usa macOS, e gli angoli si raccordano senza lo scalino che si vede
/// quando un arco di cerchio incontra un lato dritto.
private func squircle(in rect: CGRect, n: CGFloat = 5) -> CGPath {
    let path = CGMutablePath()
    let a = rect.width / 2, b = rect.height / 2
    let cx = rect.midX, cy = rect.midY
    let steps = 1024
    for i in 0...steps {
        let t = CGFloat(i) / CGFloat(steps) * 2 * .pi
        let ct = cos(t), st = sin(t)
        let x = cx + a * copysign(pow(abs(ct), 2 / n), ct)
        let y = cy + b * copysign(pow(abs(st), 2 / n), st)
        i == 0 ? path.move(to: CGPoint(x: x, y: y)) : path.addLine(to: CGPoint(x: x, y: y))
    }
    path.closeSubpath()
    return path
}

private func rounded(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

// MARK: - Il disegno

private func drawIcon(in ctx: CGContext, size: CGFloat) {
    ctx.saveGState()
    ctx.scaleBy(x: size / 1024, y: size / 1024)   // da qui in poi si ragiona in 1024

    // Il corpo dell'icona, con il margine che macOS si aspetta.
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = squircle(in: body)

    // L'ombra che stacca l'icona dallo sfondo del Dock.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 36, color: rgb(10, 20, 60, 0.35))
    ctx.addPath(shape)
    ctx.setFillColor(Palette.bottom)
    ctx.fillPath()
    ctx.restoreGState()

    // Lo sfondo in sfumatura.
    ctx.saveGState()
    ctx.addPath(shape)
    ctx.clip()
    let space = CGColorSpaceCreateDeviceRGB()
    if let g = CGGradient(colorsSpace: space,
                          colors: [Palette.top, Palette.bottom] as CFArray,
                          locations: [0, 1]) {
        ctx.drawLinearGradient(g,
                               start: CGPoint(x: 512, y: body.maxY),
                               end: CGPoint(x: 512, y: body.minY),
                               options: [])
    }
    // Un velo di luce in alto, come hanno le icone di sistema.
    if let gloss = CGGradient(colorsSpace: space,
                              colors: [rgb(255, 255, 255, 0.22), rgb(255, 255, 255, 0)] as CFArray,
                              locations: [0, 1]) {
        ctx.drawLinearGradient(gloss,
                               start: CGPoint(x: 512, y: body.maxY),
                               end: CGPoint(x: 512, y: 560),
                               options: [])
    }
    ctx.restoreGState()

    // I fogli: tre, sfalsati, per dire "cronologia" e non "appunti" e basta.
    let front = CGRect(x: 263, y: 243, width: 430, height: 470)
    let radius: CGFloat = 48

    func card(_ rect: CGRect, _ color: CGColor) {
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 22, color: rgb(12, 24, 70, 0.28))
        ctx.addPath(rounded(rect, radius))
        ctx.setFillColor(color)
        ctx.fillPath()
        ctx.restoreGState()
    }

    card(front.offsetBy(dx: 66, dy: 66), Palette.cardBack)
    card(front.offsetBy(dx: 33, dy: 33), Palette.cardMid)
    card(front, Palette.cardFront)

    // Le righe di testo sul foglio davanti.
    ctx.setFillColor(Palette.line)
    for (y, w) in [(CGFloat(574), CGFloat(300)), (478, 300), (382, 196)] {
        ctx.addPath(rounded(CGRect(x: 321, y: y - 18, width: w, height: 36), 18))
    }
    ctx.fillPath()

    // La molletta, a cavallo del bordo superiore: è lei che dice "appunti".
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -4), blur: 12, color: rgb(12, 24, 70, 0.3))
    ctx.addPath(rounded(CGRect(x: 393, y: 682, width: 170, height: 64), 28))
    ctx.setFillColor(Palette.clip)
    ctx.fillPath()
    ctx.restoreGState()
    ctx.addPath(rounded(CGRect(x: 429, y: 702, width: 98, height: 22), 11))
    ctx.setFillColor(rgb(255, 255, 255, 0.92))
    ctx.fillPath()

    ctx.restoreGState()
}

// MARK: - Scrittura dei file

private func writePNG(size: Int, to url: URL) {
    guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                              bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        FileHandle.standardError.write(Data("Contesto grafico non creato per \(size)px\n".utf8))
        exit(1)
    }
    ctx.setAllowsAntialiasing(true)
    ctx.interpolationQuality = .high
    drawIcon(in: ctx, size: CGFloat(size))
    guard let image = ctx.makeImage(),
          let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
    else {
        FileHandle.standardError.write(Data("PNG non scritta: \(url.path)\n".utf8))
        exit(1)
    }
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else {
        FileHandle.standardError.write(Data("PNG non finalizzata: \(url.path)\n".utf8))
        exit(1)
    }
}

let args = CommandLine.arguments
guard args.count == 2 else {
    FileHandle.standardError.write(Data("Uso: makeicon <cartella.iconset>\n".utf8))
    exit(2)
}
let out = URL(fileURLWithPath: args[1])
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

// Le misure che si aspetta iconutil.
let wanted: [(name: String, px: Int)] = [
    ("icon_16x16",      16), ("icon_16x16@2x",    32),
    ("icon_32x32",      32), ("icon_32x32@2x",    64),
    ("icon_128x128",   128), ("icon_128x128@2x", 256),
    ("icon_256x256",   256), ("icon_256x256@2x", 512),
    ("icon_512x512",   512), ("icon_512x512@2x", 1024),
]
for item in wanted {
    writePNG(size: item.px, to: out.appendingPathComponent("\(item.name).png"))
}
print("Scritte \(wanted.count) immagini in \(out.path)")
