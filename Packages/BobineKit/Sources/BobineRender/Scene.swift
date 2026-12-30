import BobineModel
import CoreGraphics
import CoreText
import Foundation

// Composition d'un ticket : on dessine deux fois la même scène.
// - passe « impression » : l'image en niveaux de gris ;
// - passe « masque » : blanc là où il faut tramer (photos), noir partout ailleurs.
// Les photos sont tramées (Floyd–Steinberg), le reste (texte, traits, trame Points) est simplement seuillé :
// les lettres restent nettes, même quand elles chevauchent une photo.

/// Passe de dessin.
enum Pass { case print, mask }

/// Crayon en coordonnées « écran » (origine en haut à gauche, y vers le bas).
struct Pen {
    let ctx: CGContext
    let pass: Pass

    /// Encre (noir) et papier (blanc) ; dans le masque, tout ce qui n'est pas photo est « ne pas tramer ».
    let ink: CGFloat = 0
    var paper: CGFloat { pass == .print ? 1 : 0 }

    func fill(_ path: CGPath, gray: CGFloat) {
        ctx.addPath(path)
        ctx.setFillColor(gray: gray, alpha: 1)
        ctx.fillPath()
    }

    func stroke(_ path: CGPath, width: CGFloat, gray: CGFloat = 0, dash: [CGFloat] = []) {
        ctx.saveGState()
        ctx.addPath(path)
        ctx.setStrokeColor(gray: gray, alpha: 1)
        ctx.setLineWidth(width)
        ctx.setLineCap(dash.isEmpty ? .round : .butt)
        ctx.setLineJoin(.round)
        if !dash.isEmpty { ctx.setLineDash(phase: 0, lengths: dash) }
        ctx.strokePath()
        ctx.restoreGState()
    }

    /// Image dans `rect`. `dither` : zone tramée (photo) ou seuillée (trame Points, QR code).
    func image(_ image: CGImage, in rect: CGRect, dither: Bool, smooth: Bool = true) {
        switch pass {
        case .print:
            ctx.saveGState()
            ctx.translateBy(x: rect.minX, y: rect.maxY)
            ctx.scaleBy(x: 1, y: -1)
            ctx.interpolationQuality = smooth ? .high : .none
            ctx.draw(image, in: CGRect(origin: .zero, size: rect.size))
            ctx.restoreGState()
        case .mask:
            // 0,25 : ni tramé, ni retouché (QR code, trame Points : chaque point compte).
            ctx.setFillColor(gray: dither ? 1 : 0.25, alpha: 1)
            ctx.fill(rect)
        }
    }

    func text(_ laid: LaidText, at origin: CGPoint) {
        laid.draw(ctx, at: origin)
    }

    /// Dessin tourné de `degrees` autour de `center`, dans le même sens que `rotate()` en CSS.
    func rotated(_ degrees: CGFloat, around center: CGPoint, _ body: () -> Void) {
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: degrees * .pi / 180)
        ctx.translateBy(x: -center.x, y: -center.y)
        body()
        ctx.restoreGState()
    }

    func clipped(to path: CGPath, _ body: () -> Void) {
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        body()
        ctx.restoreGState()
    }
}

/// Un morceau de ticket, empilé de haut en bas.
struct Block {
    var height: CGFloat
    var draw: (Pen, CGFloat) -> Void = { _, _ in }

    static func space(_ height: CGFloat) -> Block { Block(height: height) }
}

extension Bitmap {
    /// Retire les lignes blanches du haut et du bas, en gardant `margin` lignes : les tickets s'enchaînent sans grand blanc.
    func tightened(margin: Int = 6, top trimTop: Bool = true) -> Bitmap {
        let rowBytes = widthBytes
        func isBlank(_ row: Int) -> Bool { data[row * rowBytes ..< (row + 1) * rowBytes].allSatisfy { $0 == 0 } }
        guard let first = (0 ..< height).first(where: { !isBlank($0) }),
              let last = (0 ..< height).last(where: { !isBlank($0) }) else { return self }
        let top = trimTop ? max(0, first - margin) : 0, bottom = min(height - 1, last + margin)
        return Bitmap(width: width, height: bottom - top + 1, data: Array(data[top * rowBytes ..< (bottom + 1) * rowBytes]))
    }
}

enum Scene {
    /// Empile les blocs et produit l'image 1 bit, sans blanc perdu en haut ni en bas (bandeau continu).
    /// `trimTop: false` pour les photos : un bord très clair (ciel, neige) fait partie de l'image.
    static func render(_ blocks: [Block], width: Int = PrintHead.width, trimTop: Bool = true) -> Bitmap {
        let height = max(1, Int(ceil(blocks.reduce(0) { $0 + $1.height })))
        return render(width: width, height: height) { pen in
            var y: CGFloat = 0
            for block in blocks {
                block.draw(pen, y)
                y += block.height
            }
        }
        .tightened(top: trimTop)
    }

    static func render(width: Int, height: Int, draw: (Pen) -> Void) -> Bitmap {
        let gray = rasterize(width: width, height: height, pass: .print, draw: draw)
        let mask = rasterize(width: width, height: height, pass: .mask, draw: draw)
        return preheated(monochrome(gray, mask: mask, width: width, height: height), mask: mask)
    }

    static func rasterize(width: Int, height: Int, pass: Pass, draw: (Pen) -> Void) -> [UInt8] {
        var pixels = [UInt8](repeating: pass == .print ? 255 : 0, count: width * height)
        pixels.withUnsafeMutableBytes { buffer in
            guard let ctx = CGContext(
                data: buffer.baseAddress, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return }
            // Repère « écran » : origine en haut à gauche.
            ctx.translateBy(x: 0, y: CGFloat(height))
            ctx.scaleBy(x: 1, y: -1)
            draw(Pen(ctx: ctx, pass: pass))
        }
        return pixels
    }

    /// La tête met 2 à 3 lignes à chauffer : après du blanc, le haut des lettres et des traits ne marque pas
    /// (mesuré sur papier le 30 décembre 2026). On commence donc le noir `lead` lignes plus tôt, seulement après
    /// `cold` lignes blanches : l'intérieur des petites lettres (e, a) reste ouvert. Texte et traits uniquement.
    static func preheated(_ bitmap: Bitmap, mask: [UInt8], lead: Int = 2, cold: Int = 7) -> Bitmap {
        var data = bitmap.data
        for x in 0 ..< bitmap.width {
            var white = cold // le haut du ticket est froid
            for y in 0 ..< bitmap.height {
                guard bitmap.isBlack(x: x, y: y) else { white += 1; continue }
                if white >= cold {
                    for row in max(0, y - lead) ..< y where mask[row * bitmap.width + x] < 32 && mask[y * bitmap.width + x] < 32 {
                        data[row * bitmap.widthBytes + x / 8] |= UInt8(0x80) >> UInt8(x % 8)
                    }
                }
                white = 0
            }
        }
        return Bitmap(width: bitmap.width, height: bitmap.height, data: data)
    }

    /// Seuil partout, tramage Floyd–Steinberg dans le masque (l'erreur ne déborde pas hors des photos).
    static func monochrome(_ gray: [UInt8], mask: [UInt8], width: Int, height: Int) -> Bitmap {
        var values = gray.map(Float.init)
        let widthBytes = (width + 7) / 8
        var out = [UInt8](repeating: 0, count: widthBytes * height)
        func spread(_ index: Int, _ amount: Float) {
            if mask[index] > 127 { values[index] += amount }
        }
        for y in 0 ..< height {
            for x in 0 ..< width {
                let i = y * width + x
                let value = values[i]
                let black = value < 128
                if black { out[y * widthBytes + x / 8] |= UInt8(0x80) >> UInt8(x % 8) }
                guard mask[i] > 127 else { continue }
                let error = value - (black ? 0 : 255)
                if x + 1 < width { spread(i + 1, error * 7 / 16) }
                if y + 1 < height {
                    if x > 0 { spread(i + width - 1, error * 3 / 16) }
                    spread(i + width, error * 5 / 16)
                    if x + 1 < width { spread(i + width + 1, error / 16) }
                }
            }
        }
        return Bitmap(width: width, height: height, data: out)
    }

    /// Image en niveaux de gris à partir de pixels (1 octet par point).
    static func grayImage(_ pixels: [UInt8], width: Int, height: Int) -> CGImage? {
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
        )
    }
}
