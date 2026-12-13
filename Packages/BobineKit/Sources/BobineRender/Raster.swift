import BobineModel
import CoreGraphics
import CoreText
import Foundation

/// Conversion en image 1 bit et contenus simples (page de test, texte).
/// Uniquement CoreGraphics et CoreText : fonctionne à l'identique sur iOS et macOS,
/// et hors du fil principal (les rendus de photos peuvent tourner en tâche de fond).
public enum Raster {
    // MARK: Conversion

    /// Redimensionne l'image à la largeur de la tête et la passe en niveaux de gris (fond blanc).
    public static func grayscale(_ image: CGImage, width: Int) -> (pixels: [UInt8], height: Int) {
        let scale = Double(width) / Double(max(1, image.width))
        let height = max(1, Int((Double(image.height) * scale).rounded()))
        var pixels = [UInt8](repeating: 255, count: width * height)
        pixels.withUnsafeMutableBytes { buffer in
            guard let ctx = CGContext(
                data: buffer.baseAddress, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return }
            ctx.setFillColor(gray: 1, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
            ctx.interpolationQuality = .high
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return (pixels, height)
    }

    /// Seuil ou tramage Floyd–Steinberg vers 1 bit. `brightness` de -1 à 1 (0 = inchangé).
    public static func monochrome(_ gray: [UInt8], width: Int, height: Int, brightness: Double = 0, dithering: Bool = true) -> Bitmap {
        var values = gray.map { min(255, max(0, Double($0) + brightness * 255)) }
        let widthBytes = (width + 7) / 8
        var out = [UInt8](repeating: 0, count: widthBytes * height)
        for y in 0 ..< height {
            for x in 0 ..< width {
                let i = y * width + x
                let old = values[i]
                let isBlack = old < 128
                if isBlack { out[y * widthBytes + x / 8] |= UInt8(0x80) >> UInt8(x % 8) }
                guard dithering else { continue }
                let error = old - (isBlack ? 0 : 255)
                if x + 1 < width { values[i + 1] += error * 7 / 16 }
                if y + 1 < height {
                    if x > 0 { values[i + width - 1] += error * 3 / 16 }
                    values[i + width] += error * 5 / 16
                    if x + 1 < width { values[i + width + 1] += error / 16 }
                }
            }
        }
        return Bitmap(width: width, height: height, data: out)
    }

    /// Image quelconque → image 1 bit à la largeur de la tête.
    public static func bitmap(from image: CGImage, width: Int = PrintHead.width, brightness: Double = 0, dithering: Bool = true) -> Bitmap {
        let gray = grayscale(image, width: width)
        return monochrome(gray.pixels, width: width, height: gray.height, brightness: brightness, dithering: dithering)
    }

    /// Aperçu à l'écran de ce que l'imprimante va recevoir.
    public static func preview(_ bitmap: Bitmap) -> CGImage? {
        var pixels = [UInt8](repeating: 255, count: bitmap.width * bitmap.height)
        for y in 0 ..< bitmap.height {
            for x in 0 ..< bitmap.width where bitmap.isBlack(x: x, y: y) {
                pixels[y * bitmap.width + x] = 0
            }
        }
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(
            width: bitmap.width, height: bitmap.height,
            bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: bitmap.width,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        )
    }

    // MARK: Contenus

    /// Page de test : texte, règle graduée (pour voir où la tête coupe), dégradé et trames.
    public static func testPage(width: Int = PrintHead.width, greeting: String = "Bonjour !") -> CGImage? {
        let height = 270
        guard let canvas = Canvas(width: width, height: height) else { return nil }
        let w = CGFloat(width)

        canvas.strokeRect(CGRect(x: 1.5, y: 1.5, width: w - 3, height: CGFloat(height) - 3), lineWidth: 3)
        canvas.draw(greeting, size: 28, weight: .bold, at: CGPoint(x: 12, y: 10))
        canvas.draw("La Bobine · tête de \(width) points", size: 15, weight: .regular, at: CGPoint(x: 12, y: 48))

        // Règle : un trait tous les 16 points, un grand trait numéroté tous les 64.
        var x = 0
        while x < width {
            let major = x % 64 == 0
            canvas.fill(CGRect(x: CGFloat(x), y: 80, width: 2, height: major ? 18 : 8))
            if major, x > 0 {
                canvas.draw("\(x)", size: 10, weight: .medium, at: CGPoint(x: CGFloat(x) + 3, y: 86))
            }
            x += 16
        }

        // Dégradé du noir au blanc.
        let span = max(1, width - 24)
        for i in 0 ..< span {
            canvas.fill(CGRect(x: 12 + CGFloat(i), y: 112, width: 1, height: 40), gray: CGFloat(i) / CGFloat(span))
        }

        // Damiers de 1, 2 et 4 points.
        let third = (w - 24) / 3
        for (index, cell) in [1, 2, 4].enumerated() {
            let originX = 12 + CGFloat(index) * third
            var yy = 0
            while yy < 36 {
                var xx = 0
                while CGFloat(xx) < third - 6 {
                    if (xx / cell + yy / cell) % 2 == 0 {
                        canvas.fill(CGRect(x: originX + CGFloat(xx), y: 164 + CGFloat(yy), width: CGFloat(cell), height: CGFloat(cell)))
                    }
                    xx += cell
                }
                yy += cell
            }
        }

        canvas.draw("Fin du test ✂︎", size: 15, weight: .semibold, at: CGPoint(x: 12, y: 216))
        return canvas.makeImage()
    }

    /// Texte libre, avec retour à la ligne automatique sur la largeur de la tête (police système).
    public static func textImage(_ string: String, width: Int = PrintHead.width, fontSize: CGFloat,
                                 weight: FontWeight = .semibold, verticalMargin: CGFloat = 8) -> CGImage? {
        let margin: CGFloat = 8
        let maxWidth = CGFloat(width) - margin * 2
        let attributed = Canvas.attributed(string.isEmpty ? " " : string, size: fontSize, weight: weight)
        let textHeight = Canvas.height(of: attributed, maxWidth: maxWidth)
        let height = Int(ceil(textHeight + verticalMargin * 2))
        guard let canvas = Canvas(width: width, height: height) else { return nil }
        canvas.draw(attributed, in: CGRect(x: margin, y: verticalMargin, width: maxWidth, height: textHeight))
        return canvas.makeImage()
    }
}

/// Graisse de la police système.
public enum FontWeight: Sendable {
    case regular, medium, semibold, bold

    var value: CGFloat {
        switch self {
        case .regular: 0
        case .medium: 0.23
        case .semibold: 0.3
        case .bold: 0.4
        }
    }
}
