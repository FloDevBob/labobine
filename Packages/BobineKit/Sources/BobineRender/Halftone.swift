import CoreGraphics
import Foundation

/// Préparation des photos : niveaux de gris à la largeur de la bande (jamais recadrées), réglages de chaque mise en page.
enum PhotoPrep {
    /// Photo entière (jamais recadrée) à la largeur `width`, en niveaux de gris : hauteur selon son format.
    static func fitted(_ image: CGImage, width: Int) -> (pixels: [UInt8], height: Int) {
        Raster.grayscale(image, width: width)
    }

    /// Filtres CSS `contrast()` puis `brightness()` sur une image en niveaux de gris.
    static func adjust(_ pixels: [UInt8], contrast: Double, brightness: Double = 1) -> [UInt8] {
        pixels.map { value in
            let v = ((Double(value) / 255 - 0.5) * contrast + 0.5) * brightness
            return UInt8(max(0, min(255, (v * 255).rounded())))
        }
    }

    /// Petits points blancs de BD (le `radial-gradient` du site) : blanc à 60 % au centre de chaque case.
    static func comicDots(_ pixels: [UInt8], width: Int, height: Int, cell: CGFloat, radius: CGFloat) -> [UInt8] {
        var out = pixels
        for y in 0 ..< height {
            for x in 0 ..< width {
                let cx = (floor(CGFloat(x) / cell) + 0.5) * cell
                let cy = (floor(CGFloat(y) / cell) + 0.5) * cell
                let dx = CGFloat(x) + 0.5 - cx
                let dy = CGFloat(y) + 0.5 - cy
                guard dx * dx + dy * dy <= radius * radius else { continue }
                let i = y * width + x
                out[i] = UInt8(min(255, Double(out[i]) + (255 - Double(out[i])) * 0.6))
            }
        }
        return out
    }
}

/// Trame « Points » (docs/PLAN.md § 5) : le même calcul que web/src/halftone.ts, à garder en phase.
/// Points ronds sur une grille inclinée à 45°, espacement 6 points d'impression,
/// rayon = 6 × 0,71 × √(sombre), image éclaircie avant (gamma 0,7).
enum Halftone {
    static let spacing: CGFloat = 6
    static let radiusFactor: CGFloat = 0.71
    static let gamma: CGFloat = 0.7

    /// `gray` : image en niveaux de gris `width` × `height`. Renvoie une image noir sur blanc (points lissés).
    static func render(_ gray: [UInt8], width: Int, height: Int) -> [UInt8] {
        func lum(_ x: CGFloat, _ y: CGFloat) -> CGFloat {
            let xi = min(width - 1, max(0, Int(x.rounded())))
            let yi = min(height - 1, max(0, Int(y.rounded())))
            return CGFloat(gray[yi * width + xi]) / 255
        }
        var out = [UInt8](repeating: 255, count: width * height)
        out.withUnsafeMutableBytes { buffer in
            guard let ctx = CGContext(
                data: buffer.baseAddress, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return }
            ctx.translateBy(x: 0, y: CGFloat(height))
            ctx.scaleBy(x: 1, y: -1)
            ctx.setFillColor(gray: 0, alpha: 1)
            let cos = CGFloat(0.5).squareRoot()
            let sin = cos
            let reach = Int(ceil(CGFloat(width + height) / spacing)) + 2
            for i in -reach ... reach {
                for j in -reach ... reach {
                    let u = CGFloat(i) * spacing
                    let v = CGFloat(j) * spacing
                    let x = u * cos - v * sin + CGFloat(width) / 2
                    let y = u * sin + v * cos + CGFloat(height) / 2
                    if x < -spacing || y < -spacing || x > CGFloat(width) + spacing || y > CGFloat(height) + spacing { continue }
                    let b = (lum(x, y) * 2 + lum(x - 2, y) + lum(x + 2, y) + lum(x, y - 2) + lum(x, y + 2)) / 6
                    let dark = 1 - pow(b, gamma)
                    let r = spacing * radiusFactor * dark.squareRoot()
                    if r < 0.35 { continue }
                    ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
                }
            }
        }
        return out
    }
}
