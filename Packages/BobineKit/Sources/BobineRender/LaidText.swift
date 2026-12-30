import CoreGraphics
import CoreText
import Foundation

/// Réglages d'un texte, repris du CSS du site.
struct TextSpec {
    var font: CTFont
    /// Interligne, en multiple de la taille (`line-height`).
    var lineHeight: CGFloat = 1.2
    /// Approche, en fraction de la taille (`letter-spacing` en em).
    var tracking: CGFloat = 0
    /// Marge de chaque côté d'un mot (le `padding` des boutons-mots du site).
    var wordPadding: CGFloat = 0
    var uppercase = false
    var centered = false
    /// Lignes équilibrées (`text-wrap: balance`).
    var balance = true
    /// Encre ajoutée autour des lettres, en points d'impression (`BobineFont.thickening`) : un trait de 1 ou 2 points sort pâle.
    /// Ne change ni la largeur des mots ni les coupures de lignes.
    var thicken: CGFloat = 0

    var size: CGFloat { CTFontGetSize(font) }
}

/// Texte mis en lignes, prêt à dessiner, avec la position de chaque mot (pour les marques).
///
/// Les mots sont ceux du site : le texte découpé sur les espaces (`text.split(/\s+/)`),
/// recollés avec une seule espace. Les index des marques désignent ces mots.
struct LaidText {
    struct Line {
        let line: CTLine
        let range: CFRange
        let width: CGFloat
    }

    let lines: [Line]
    let lineHeight: CGFloat
    let ascent: CGFloat
    let descent: CGFloat
    let wordRanges: [CFRange]
    let spec: TextSpec
    /// Largeur disponible (pour centrer).
    let boxWidth: CGFloat

    var height: CGFloat { lineHeight * CGFloat(lines.count) }

    static func words(_ text: String) -> [String] {
        text.split(whereSeparator: \.isWhitespace).map(String.init)
    }

    init(_ text: String, spec: TextSpec, maxWidth: CGFloat) {
        self.init(words: Self.words(text), spec: spec, maxWidth: maxWidth)
    }

    init(words rawWords: [String], spec: TextSpec, maxWidth: CGFloat) {
        let words = spec.uppercase ? rawWords.map { $0.uppercased(with: Locale(identifier: "fr_FR")) } : rawWords
        self.spec = spec
        boxWidth = maxWidth

        // Chaîne et position de chaque mot (en unités UTF-16, comme CoreText).
        var string = ""
        var ranges: [CFRange] = []
        for (index, word) in words.enumerated() {
            if index > 0 { string += " " }
            ranges.append(CFRange(location: string.utf16.count, length: word.utf16.count))
            string += word
        }
        wordRanges = ranges

        let size = spec.size
        let attributed = NSMutableAttributedString(string: string, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): spec.font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0, alpha: 1),
            NSAttributedString.Key(kCTKernAttributeName as String): spec.tracking * size,
        ])
        if spec.thicken > 0 {
            // Valeur négative : remplir et tracer le contour ; en pourcentage de la taille.
            attributed.addAttribute(NSAttributedString.Key(kCTStrokeWidthAttributeName as String),
                                    value: -spec.thicken / size * 100, range: NSRange(location: 0, length: attributed.length))
        }
        // L'espace porte aussi les marges des deux mots qu'elle sépare.
        let nsString = string as NSString
        for index in 0 ..< nsString.length where nsString.character(at: index) == 0x20 {
            attributed.addAttribute(NSAttributedString.Key(kCTKernAttributeName as String),
                                    value: spec.tracking * size + spec.wordPadding * 2,
                                    range: NSRange(location: index, length: 1))
        }

        ascent = CTFontGetAscent(spec.font)
        descent = CTFontGetDescent(spec.font)
        lineHeight = (size * spec.lineHeight).rounded()

        let typesetter = CTTypesetterCreateWithAttributedString(attributed)
        let length = attributed.length
        let usable = maxWidth - spec.wordPadding * 2

        func breaks(_ width: CGFloat) -> [CFRange] {
            var result: [CFRange] = []
            var start = 0
            while start < length {
                let count = max(1, CTTypesetterSuggestLineBreak(typesetter, start, Double(width)))
                result.append(CFRange(location: start, length: count))
                start += count
            }
            return result
        }

        var ranges2 = breaks(usable)
        // Équilibrage : la plus petite largeur qui garde le même nombre de lignes.
        if spec.balance, ranges2.count > 1 {
            let count = ranges2.count
            var low: CGFloat = 1
            var high = usable
            while high - low > 1 {
                let mid = (low + high) / 2
                if breaks(mid).count <= count { high = mid } else { low = mid }
            }
            ranges2 = breaks(high)
        }

        lines = ranges2.map { range in
            let line = CTTypesetterCreateLine(typesetter, range)
            let width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil)) - CGFloat(CTLineGetTrailingWhitespaceWidth(line))
            return Line(line: line, range: range, width: width)
        }
    }

    /// Ligne de base de la ligne `index`, depuis le haut du bloc (demi-interlignage réparti comme en CSS).
    func baseline(_ index: Int) -> CGFloat {
        CGFloat(index) * lineHeight + (lineHeight - (ascent + descent)) / 2 + ascent
    }

    /// Début de la ligne, marge du premier mot comprise.
    func lineStart(_ index: Int) -> CGFloat {
        let full = lines[index].width + spec.wordPadding * 2
        return (spec.centered ? (boxWidth - full) / 2 : 0) + spec.wordPadding
    }

    /// Largeur réellement occupée (la plus longue ligne).
    var usedWidth: CGFloat {
        (lines.map(\.width).max() ?? 0) + spec.wordPadding * 2
    }

    func draw(_ ctx: CGContext, at origin: CGPoint) {
        ctx.saveGState()
        // Repère « écran » (y vers le bas) : on retourne les glyphes.
        ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        for index in lines.indices {
            ctx.textPosition = CGPoint(x: origin.x + lineStart(index), y: origin.y + baseline(index))
            CTLineDraw(lines[index].line, ctx)
        }
        ctx.restoreGState()
    }

    /// Cadre du mot `index` (marges comprises, hauteur d'une ligne), relatif au coin du bloc.
    func wordBox(_ index: Int) -> CGRect? {
        guard wordRanges.indices.contains(index) else { return nil }
        let word = wordRanges[index]
        guard let lineIndex = lines.firstIndex(where: { word.location >= $0.range.location && word.location < $0.range.location + $0.range.length }) else { return nil }
        let line = lines[lineIndex]
        let end = min(word.location + word.length, line.range.location + line.range.length)
        let x0 = CTLineGetOffsetForStringIndex(line.line, word.location, nil)
        let x1 = CTLineGetOffsetForStringIndex(line.line, end, nil)
        let start = lineStart(lineIndex)
        return CGRect(x: start + x0 - spec.wordPadding, y: CGFloat(lineIndex) * lineHeight,
                      width: x1 - x0 + spec.wordPadding * 2, height: lineHeight)
    }
}
