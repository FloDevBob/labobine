import CoreGraphics
import CoreText
import Foundation

/// Toile en niveaux de gris, fond blanc, avec des coordonnées « écran » (origine en haut à gauche).
/// CoreGraphics compte de bas en haut : la conversion est faite ici, une fois pour toutes.
final class Canvas {
    let width: Int
    let height: Int
    let context: CGContext

    init?(width: Int, height: Int) {
        guard width > 0, height > 0, let ctx = CGContext(
            data: nil, width: width, height: height,
            bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }
        self.width = width
        self.height = height
        context = ctx
        ctx.setFillColor(gray: 1, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
    }

    func makeImage() -> CGImage? { context.makeImage() }

    /// Rectangle « écran » → rectangle CoreGraphics.
    private func flip(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.minX, y: CGFloat(height) - rect.maxY, width: rect.width, height: rect.height)
    }

    func fill(_ rect: CGRect, gray: CGFloat = 0) {
        context.setFillColor(gray: gray, alpha: 1)
        context.fill(flip(rect))
    }

    func strokeRect(_ rect: CGRect, lineWidth: CGFloat, gray: CGFloat = 0) {
        context.setStrokeColor(gray: gray, alpha: 1)
        context.setLineWidth(lineWidth)
        context.stroke(flip(rect))
    }

    // MARK: Texte

    static func font(size: CGFloat, weight: FontWeight) -> CTFont {
        let base = CTFontCreateUIFontForLanguage(.system, size, nil) ?? CTFontCreateWithName("Helvetica" as CFString, size, nil)
        let traits = [kCTFontWeightTrait: weight.value] as CFDictionary
        let descriptor = CTFontDescriptorCreateCopyWithAttributes(
            CTFontCopyFontDescriptor(base),
            [kCTFontTraitsAttribute: traits] as CFDictionary
        )
        return CTFontCreateWithFontDescriptor(descriptor, size, nil)
    }

    static func attributed(_ string: String, size: CGFloat, weight: FontWeight) -> NSAttributedString {
        attributed(string, font: font(size: size, weight: weight))
    }

    static func attributed(_ string: String, font: CTFont, alignment: CTTextAlignment = .left) -> NSAttributedString {
        let black = CGColor(gray: 0, alpha: 1)
        var align = alignment
        let paragraph = withUnsafeBytes(of: &align) { buffer in
            var setting = CTParagraphStyleSetting(spec: .alignment, valueSize: MemoryLayout<CTTextAlignment>.size, value: buffer.baseAddress!)
            return CTParagraphStyleCreate(&setting, 1)
        }
        return NSAttributedString(string: string, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): black,
            NSAttributedString.Key(kCTParagraphStyleAttributeName as String): paragraph,
        ])
    }

    /// Bloc de texte sur toute la largeur, avec marges : image prête à convertir en 1 bit.
    static func textBlock(_ text: NSAttributedString, width: Int, margin: CGFloat = 8, top: CGFloat = 0, bottom: CGFloat = 0) -> CGImage? {
        let maxWidth = CGFloat(width) - margin * 2
        let textHeight = height(of: text, maxWidth: maxWidth)
        guard let canvas = Canvas(width: width, height: Int(ceil(textHeight + top + bottom))) else { return nil }
        canvas.draw(text, in: CGRect(x: margin, y: top, width: maxWidth, height: textHeight))
        return canvas.makeImage()
    }

    /// Hauteur du texte mis en page sur `maxWidth`.
    static func height(of text: NSAttributedString, maxWidth: CGFloat) -> CGFloat {
        let framesetter = CTFramesetterCreateWithAttributedString(text)
        let size = CTFramesetterSuggestFrameSizeWithConstraints(
            framesetter, CFRange(location: 0, length: text.length), nil,
            CGSize(width: maxWidth, height: .greatestFiniteMagnitude), nil
        )
        return ceil(size.height)
    }

    /// Texte sur une ligne, coin haut gauche en `point`.
    func draw(_ string: String, size: CGFloat, weight: FontWeight, at point: CGPoint) {
        let text = Self.attributed(string, size: size, weight: weight)
        let line = CTLineCreateWithAttributedString(text)
        var ascent: CGFloat = 0
        var descent: CGFloat = 0
        var leading: CGFloat = 0
        let lineWidth = CTLineGetTypographicBounds(line, &ascent, &descent, &leading)
        draw(text, in: CGRect(x: point.x, y: point.y, width: ceil(lineWidth) + 2, height: ceil(ascent + descent + leading) + 2))
    }

    /// Texte avec retour à la ligne dans un cadre « écran ».
    func draw(_ text: NSAttributedString, in rect: CGRect) {
        let framesetter = CTFramesetterCreateWithAttributedString(text)
        let path = CGPath(rect: flip(rect), transform: nil)
        let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: 0, length: text.length), path, nil)
        context.saveGState()
        context.textMatrix = .identity
        CTFrameDraw(frame, context)
        context.restoreGState()
    }
}
