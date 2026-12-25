import BobineModel
import CoreGraphics
import CoreImage
import CoreText
import Foundation
import ImageIO

/// Pied commun à tous les envois : « — Nom » à gauche, l'heure à droite, puis le séparateur.
public struct TicketFooter: Sendable {
    public var name: String
    /// Heure déjà formatée (« 22:41 »), ou nil si la soirée ne l'imprime pas.
    public var time: String?
    public var separator: Separator

    public init(name: String, time: String?, separator: Separator) {
        self.name = name
        self.time = time
        self.separator = separator
    }
}

/// Rendu des tickets de la bande, à la largeur de la tête (384 points), d'après les maquettes du site
/// (docs/PLAN.md § 5). Les tailles du site sont agrandies dans le même rapport que la largeur du ticket :
/// les lignes se coupent comme dans l'aperçu de l'invité.
///
/// Bandeau continu : aucun blanc ajouté avant le premier élément ; chaque ticket se termine par son séparateur.
public enum TicketRender {
    static let width = PrintHead.width
    static let margin: CGFloat = 10
    /// Largeur utile : la tête moins les marges.
    static var inner: CGFloat { CGFloat(width) - margin * 2 }

    /// Texte : le ticket « Écrire » du site fait 264 px de large (300 − 2 × 18).
    static let textScale = inner / 264
    /// Photo : le ticket « Photo » fait 270 px de large (310 − 2 × 20).
    static let photoScale = inner / 270
    /// Ticket QR : la maquette fait 200 px de large (232 − 2 × 16).
    static let qrScale = inner / 200

    // MARK: Texte

    /// Taille en px sur le site (`.ticket-text[data-font][data-size]`).
    static func cssSize(_ font: TextStyle.Font, _ size: TextStyle.Size) -> CGFloat {
        switch (font, size) {
        case (.hand, .M): 26
        case (.hand, .L): 34
        case (.hand, .XL): 80
        case (.sans, .M): 19
        case (.sans, .L): 25
        case (.sans, .XL): 54
        case (.type, .M): 20
        case (.type, .L): 26
        case (.type, .XL): 56
        }
    }

    static func textSpec(_ style: TextStyle) -> TextSpec {
        let size = (cssSize(style.font, style.size) * textScale).rounded()
        let lineHeight: CGFloat = style.size == .XL ? 1.05 : 1.2
        switch style.font {
        case .hand:
            return TextSpec(font: BobineFont.caveat.ctFont(size: size), lineHeight: lineHeight, wordPadding: 2 * textScale)
        case .sans:
            return TextSpec(font: BobineFont.bricolage.ctFont(size: size), lineHeight: lineHeight, tracking: -0.01,
                            wordPadding: 2 * textScale, uppercase: true)
        case .type:
            return TextSpec(font: BobineFont.courier.ctFont(size: size), lineHeight: lineHeight, wordPadding: 2 * textScale)
        }
    }

    /// Mot texte : police, taille et marques choisies par l'invité, lignes équilibrées.
    public static func text(_ text: String, style: TextStyle = TextStyle(), footer: TicketFooter) -> Bitmap {
        let laid = LaidText(text, spec: textSpec(style), maxWidth: inner)
        let marks = style.marks
        let body = Block(height: laid.height) { pen, y in
            let origin = CGPoint(x: margin, y: y)
            pen.text(laid, at: origin)
            for (index, mark) in marks {
                guard let box = laid.wordBox(index)?.offsetBy(dx: origin.x, dy: origin.y) else { continue }
                switch mark {
                case .circle:
                    // `.mark-circle` : left −10 %, top −14 %, width 120 %, height 128 %.
                    let rect = CGRect(x: box.minX - box.width * 0.1, y: box.minY - box.height * 0.14,
                                      width: box.width * 1.2, height: box.height * 1.28)
                    pen.stroke(Shapes.circle(in: rect), width: 2.4 * textScale)
                case .under:
                    // `.mark-under` : 9 px de haut, bas à 2 px sous le mot.
                    let height = 9 * textScale
                    let rect = CGRect(x: box.minX, y: box.maxY + 2 * textScale - height, width: box.width, height: height)
                    pen.stroke(Shapes.underline(in: rect), width: 2.6 * textScale)
                }
            }
        }
        return Scene.render([.space(ribbonGap), body, .space(10)] + footerBlocks(footer))
    }

    /// Version M3 conservée pour les appels existants : taille seule, police manuscrite.
    public static func text(_ text: String, size: TextStyle.Size, footer: TicketFooter) -> Bitmap {
        self.text(text, style: TextStyle(size: size), footer: footer)
    }

    // MARK: Photo

    /// Photo dans sa mise en page (maquette Web_Photo), légende dessous.
    /// La photo n'est jamais recadrée : elle prend toute la largeur utile et la hauteur de son format.
    public static func photo(_ image: CGImage, layout: PhotoLayout = .full, caption: String?, footer: TicketFooter) -> Bitmap {
        let caption = caption?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        let blocks: [Block] = switch layout {
        case .full, .polaroid: full(image, caption: caption)
        case .comic: comic(image, caption: caption)
        case .points: points(image, caption: caption)
        case .wanted: wanted(image, caption: caption)
        }
        return Scene.render(blocks + [.space(10)] + footerBlocks(footer), trimTop: false)
    }

    /// Photo ordinaire à la largeur `width` : niveaux de gris, `contrast(1.15)` comme l'aperçu, tramée à l'impression.
    static func plainPhoto(_ image: CGImage, width: Int) -> (image: CGImage?, height: CGFloat) {
        let gray = PhotoPrep.fitted(image, width: width)
        let pixels = PhotoPrep.adjust(gray.pixels, contrast: 1.15)
        return (Scene.grayImage(pixels, width: width, height: gray.height), CGFloat(gray.height))
    }

    /// Pleine : photo sur toute la largeur, coins arrondis, légende en gras.
    static func full(_ image: CGImage, caption: String?) -> [Block] {
        let s = photoScale
        let photo = plainPhoto(image, width: Int(inner))
        var blocks = [Block.space(ribbonGap), Block(height: photo.height) { pen, y in
            let rect = CGRect(x: margin, y: y, width: inner, height: photo.height)
            let shape = Shapes.rect(rect, radius: 18 * s)
            pen.fill(shape, gray: pen.paper)
            if let picture = photo.image {
                pen.clipped(to: shape) { pen.image(picture, in: rect, dither: true) }
            }
        }]
        if let caption {
            let spec = TextSpec(font: BobineFont.bricolage.ctFont(size: (19 * s).rounded()), lineHeight: 1.2)
            blocks += [.space((10 * s).rounded()), textBlock(LaidText(caption, spec: spec, maxWidth: inner))]
        }
        return blocks
    }

    /// BD : cadre noir épais, image très contrastée à petits points, encart « PENDANT CE TEMPS… », légende Bangers encadrée.
    static func comic(_ image: CGImage, caption: String?) -> [Block] {
        let s = photoScale
        let border = (3 * s).rounded()
        let innerWidth = Int(inner - border * 2)
        let gray = PhotoPrep.fitted(image, width: innerWidth)
        var pixels = PhotoPrep.adjust(gray.pixels, contrast: 2.6, brightness: 1.12)
        pixels = PhotoPrep.comicDots(pixels, width: innerWidth, height: gray.height, cell: 5 * s,
                                     radius: 5 * s * 0.3 * CGFloat(2).squareRoot() / 2 + 0.4)
        let photo = Scene.grayImage(pixels, width: innerWidth, height: gray.height)
        let outerHeight = CGFloat(gray.height) + border * 2

        let boxSpec = TextSpec(font: BobineFont.bangers.ctFont(size: (15 * s).rounded()), lineHeight: 1.15, tracking: 0.04, balance: false)
        let boxText = LaidText("PENDANT CE TEMPS…", spec: boxSpec, maxWidth: inner)

        var blocks = [Block.space(ribbonGap), Block(height: outerHeight) { pen, y in
            let frame = CGRect(x: margin, y: y, width: inner, height: outerHeight)
            pen.rotated(-0.6, around: CGPoint(x: frame.midX, y: frame.midY)) {
                pen.fill(Shapes.rect(frame), gray: pen.ink)
                let picture = frame.insetBy(dx: border, dy: border)
                pen.fill(Shapes.rect(picture), gray: pen.paper)
                if let photo { pen.image(photo, in: picture, dither: true) }
                // Encart : 8 px du coin, marge 3 × 8 px, bord 2,5 px, tourné de −2°.
                let padX = 8 * s
                let padY = 3 * s
                let box = CGRect(x: picture.minX + 8 * s, y: picture.minY + 8 * s,
                                 width: boxText.usedWidth + padX * 2, height: boxText.height + padY * 2)
                pen.rotated(-2, around: CGPoint(x: box.midX, y: box.midY)) {
                    pen.fill(Shapes.rect(box), gray: pen.paper)
                    pen.stroke(Shapes.rect(box), width: 2.5 * s)
                    pen.text(boxText, at: CGPoint(x: box.minX + padX, y: box.minY + padY))
                }
            }
        }]
        if let caption {
            let line = 2.5 * s
            let padX = 8 * s
            let padY = 4 * s
            let spec = TextSpec(font: BobineFont.bangers.ctFont(size: (22 * s).rounded()), lineHeight: 1.15, tracking: 0.04,
                                uppercase: true, centered: true)
            let laid = LaidText(caption, spec: spec, maxWidth: inner - (line + padX) * 2)
            blocks += [.space((10 * s).rounded()), Block(height: laid.height + (line + padY) * 2) { pen, y in
                let box = CGRect(x: margin, y: y, width: inner, height: laid.height + (line + padY) * 2)
                pen.stroke(Shapes.rect(box.insetBy(dx: line / 2, dy: line / 2)), width: line)
                pen.text(laid, at: CGPoint(x: box.minX + line + padX, y: box.minY + line + padY))
            }]
        }
        return blocks
    }

    /// Points : trame de points ronds (même calcul que l'aperçu du site), légende à la machine à écrire.
    static func points(_ image: CGImage, caption: String?) -> [Block] {
        let s = photoScale
        let width = Int(inner)
        let gray = PhotoPrep.fitted(image, width: width)
        let dots = Halftone.render(gray.pixels, width: width, height: gray.height)
        let photo = Scene.grayImage(dots, width: width, height: gray.height)
        let height = CGFloat(gray.height)
        var blocks = [Block.space(ribbonGap), Block(height: height) { pen, y in
            let rect = CGRect(x: margin, y: y, width: inner, height: height)
            let shape = Shapes.rect(rect, radius: 6 * s)
            if let photo {
                // Pas de lissage : un point de trame = des points d'impression entiers.
                pen.clipped(to: shape) { pen.image(photo, in: rect, dither: false, smooth: false) }
            }
        }]
        if let caption {
            let spec = TextSpec(font: BobineFont.specialElite.ctFont(size: (16 * s).rounded()), lineHeight: 1.25, centered: true)
            blocks += [.space((10 * s).rounded()), textBlock(LaidText(caption, spec: spec, maxWidth: inner))]
        }
        return blocks
    }

    /// Recherché·e : avis de recherche de western. Titre, photo dans un cadre épais,
    /// « pour : légende », puis la récompense (fixe).
    static func wanted(_ image: CGImage, caption: String?) -> [Block] {
        let s = photoScale
        let border = (4 * s).rounded()
        let photo = plainPhoto(image, width: Int(inner - border * 2))
        let outerHeight = photo.height + border * 2
        let title = LaidText("RECHERCHÉ·E", spec: TextSpec(font: BobineFont.specialElite.ctFont(size: (30 * s).rounded()), lineHeight: 1,
                                                          tracking: 0.06, centered: true, balance: false), maxWidth: inner)
        var blocks = [Block.space(ribbonGap), textBlock(title), .space((10 * s).rounded()), Block(height: outerHeight) { pen, y in
            let frame = CGRect(x: margin, y: y, width: inner, height: outerHeight)
            pen.fill(Shapes.rect(frame), gray: pen.ink)
            let picture = frame.insetBy(dx: border, dy: border)
            pen.fill(Shapes.rect(picture), gray: pen.paper)
            if let image = photo.image { pen.image(image, in: picture, dither: true) }
        }]
        if let caption {
            let spec = TextSpec(font: BobineFont.specialElite.ctFont(size: (16 * s).rounded()), lineHeight: 1.25, centered: true)
            blocks += [.space((8 * s).rounded()), textBlock(LaidText("pour : \(caption)", spec: spec, maxWidth: inner))]
        }
        let reward = TextSpec(font: BobineFont.bricolage.ctFont(size: (13 * s).rounded()), lineHeight: 1.2, uppercase: true, centered: true)
        blocks += [.space((6 * s).rounded()), textBlock(LaidText("Récompense : une part de gâteau", spec: reward, maxWidth: inner))]
        return blocks
    }

    // MARK: Sticker

    /// Largeur du sticker sur la bande : deux tiers de la tête, centré (256 points, la taille des PNG : aucun agrandissement).
    static let stickerWidth = PrintHead.width * 2 / 3

    /// Dessin d'un sticker (PNG tiré de web/src/stickers/*.svg par scripts/stickers.sh), ou nil s'il est inconnu.
    static func stickerImage(_ id: String) -> CGImage? {
        guard id.allSatisfy({ $0.isLetter && $0.isLowercase }),
              let url = Bundle.module.url(forResource: id, withExtension: "png", subdirectory: "Stickers"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    /// Retire les lignes vides en haut et en bas du dessin : pas de papier perdu autour d'un sticker tout en largeur.
    static func croppedVertically(_ art: CGImage) -> CGImage {
        let width = art.width, height = art.height
        // Sur papier blanc : que le fond du PNG soit transparent ou blanc, seules les lignes dessinées comptent.
        var gray = [UInt8](repeating: 255, count: width * height)
        gray.withUnsafeMutableBytes { buffer in
            let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
            context?.draw(art, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        func hasInk(_ row: Int) -> Bool { gray[row * width ..< (row + 1) * width].contains { $0 < 240 } }
        guard let top = (0 ..< height).first(where: hasInk), let bottom = (0 ..< height).last(where: hasInk) else { return art }
        return art.cropping(to: CGRect(x: 0, y: top, width: width, height: bottom - top + 1)) ?? art
    }

    /// Sticker : le dessin sur deux tiers de la largeur, centré, ses couleurs tramées ; petit mot au manuscrit dessous.
    public static func sticker(_ id: String, caption: String?, footer: TicketFooter) -> Bitmap {
        let caption = caption?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        let side = CGFloat(stickerWidth)
        var blocks: [Block] = [.space(ribbonGap)]
        if let art = stickerImage(id).map(croppedVertically) {
            let height = (side * CGFloat(art.height) / CGFloat(art.width)).rounded()
            blocks.append(Block(height: height) { pen, y in
                let rect = CGRect(x: ((CGFloat(width) - side) / 2).rounded(), y: y, width: side, height: height)
                // Le PNG a un fond transparent : papier dessous, puis le dessin, tramé comme une photo.
                pen.fill(Shapes.rect(rect), gray: pen.paper)
                pen.image(art, in: rect, dither: true)
            })
        } else {
            // Sticker inconnu de cette version de l'app : on imprime au moins son nom.
            let spec = TextSpec(font: BobineFont.specialElite.ctFont(size: 24), centered: true)
            blocks.append(textBlock(LaidText("[sticker \(id)]", spec: spec, maxWidth: inner)))
        }
        if let caption {
            let spec = TextSpec(font: BobineFont.caveat.ctFont(size: (24 * textScale).rounded()), centered: true)
            blocks += [.space(8), textBlock(LaidText(caption, spec: spec, maxWidth: inner))]
        }
        return Scene.render(blocks + [.space(10)] + footerBlocks(footer))
    }

    // MARK: Mot de l'hôte

    /// Mot de l'hôte, imprimé directement depuis l'app (pas d'envoi en base).
    public static func hostMessage(_ text: String, separator: Separator) -> Bitmap {
        let title = LaidText("MOT DE L'HÔTE", spec: TextSpec(font: BobineFont.specialElite.ctFont(size: 20), tracking: 0.3, centered: true), maxWidth: inner)
        let body = LaidText(text, spec: TextSpec(font: BobineFont.caveat.ctFont(size: (34 * textScale).rounded()), centered: true), maxWidth: inner)
        return Scene.render([.space(ribbonGap), textBlock(title), .space(8), textBlock(body), .space(8)] + separatorBlocks(separator))
    }

    // MARK: Ticket QR

    /// Ticket d'ouverture (maquette Ticket_QR) : nom de la soirée, QR code vers le site, code à taper.
    public static func qrTicket(partyName: String, code: String, url: URL, siteLabel: String) -> Bitmap? {
        guard let qr = qrImage(url.absoluteString, size: 260) else { return nil }
        let s = qrScale
        let gap = (12 * s).rounded()
        let typewriter = { (size: CGFloat) in BobineFont.specialElite.ctFont(size: (size * s).rounded()) }
        let stars = LaidText("* * * * * * * *", spec: TextSpec(font: typewriter(11), tracking: 0.3, centered: true), maxWidth: inner)
        let brand = LaidText("LA BOBINE", spec: TextSpec(font: BobineFont.bricolage.ctFont(size: (30 * s).rounded()), lineHeight: 1,
                                                         tracking: -0.03, centered: true), maxWidth: inner)
        let name = LaidText(partyName, spec: TextSpec(font: typewriter(14), centered: true), maxWidth: inner)
        let pitch = LaidText("Scanne-moi, envoie tes mots et tes photos : ils s'impriment ici.",
                             spec: TextSpec(font: BobineFont.bricolage.ctFont(size: (13 * s).rounded(), weight: 500), lineHeight: 1.3, centered: true),
                             maxWidth: inner)
        let codeText = LaidText(code, spec: TextSpec(font: typewriter(22), tracking: 0.12, balance: false), maxWidth: inner)
        let site = LaidText(siteLabel, spec: TextSpec(font: typewriter(10), centered: true), maxWidth: inner)

        let qrSide = CGFloat(qr.width)
        let qrBlock = Block(height: qrSide) { pen, y in
            pen.image(qr, in: CGRect(x: ((CGFloat(width) - qrSide) / 2).rounded(), y: y, width: qrSide, height: qrSide),
                      dither: false, smooth: false)
        }
        // Code encadré : bord 2 px, marge 4 × 10 px.
        let line = (2 * s).rounded()
        let padX = 10 * s
        let padY = 4 * s
        let codeBox = CGSize(width: codeText.usedWidth + (padX + line) * 2, height: codeText.height + (padY + line) * 2)
        let codeBlock = Block(height: codeBox.height) { pen, y in
            let box = CGRect(x: ((CGFloat(width) - codeBox.width) / 2).rounded(), y: y, width: codeBox.width, height: codeBox.height)
            pen.stroke(Shapes.rect(box.insetBy(dx: line / 2, dy: line / 2)), width: line)
            pen.text(codeText, at: CGPoint(x: box.minX + line + padX, y: box.minY + line + padY))
        }

        return Scene.render([
            .space(22), textBlock(stars), .space(gap), textBlock(brand), .space(gap), textBlock(name), .space(gap),
            textBlock(pitch), .space(gap + 6), qrBlock, .space(gap + 6), codeBlock, .space(gap), textBlock(site),
            .space(gap), textBlock(stars), .space(34),
        ])
    }

    /// QR code net (modules entiers, sans lissage), environ `size` points de côté.
    static func qrImage(_ text: String, size: Int) -> CGImage? {
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(Data(text.utf8), forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let output = filter.outputImage else { return nil }
        let modules = Int(output.extent.width)
        let scale = max(1, size / max(1, modules))
        let scaled = output.transformed(by: CGAffineTransform(scaleX: CGFloat(scale), y: CGFloat(scale)))
        return CIContext(options: [.useSoftwareRenderer: true]).createCGImage(scaled, from: scaled.extent)
    }

    // MARK: Pied et séparateur

    /// Blanc laissé en tête d'un ticket, après le séparateur du précédent.
    static let ribbonGap: CGFloat = 6

    /// `— Nom` et l'heure en Special Elite, sous un filet pointillé (`.ticket-foot`), puis le séparateur.
    static func footerBlocks(_ footer: TicketFooter) -> [Block] {
        let font = BobineFont.specialElite.ctFont(size: 18)
        let time = footer.time.map { LaidText($0, spec: TextSpec(font: font, balance: false), maxWidth: inner) }
        let nameWidth = inner - (time.map { $0.usedWidth + 12 } ?? 0)
        let name = LaidText("— \(footer.name)", spec: TextSpec(font: font, balance: false), maxWidth: nameWidth)
        let block = Block(height: 12 + name.height) { pen, y in
            pen.stroke(Shapes.line(from: CGPoint(x: margin, y: y + 1), to: CGPoint(x: CGFloat(width) - margin, y: y + 1)),
                       width: 2, dash: [5, 4])
            pen.text(name, at: CGPoint(x: margin, y: y + 12))
            if let time {
                pen.text(time, at: CGPoint(x: CGFloat(width) - margin - time.usedWidth, y: y + 12))
            }
        }
        return [block] + separatorBlocks(footer.separator)
    }

    static func separatorBlocks(_ separator: Separator) -> [Block] {
        let height: CGFloat = 34
        switch separator {
        case .none:
            return [.space(36)]
        case .stars:
            let stars = LaidText("* * * * * * * *", spec: TextSpec(font: BobineFont.specialElite.ctFont(size: 20), tracking: 0.3, centered: true),
                                 maxWidth: inner)
            return [Block(height: height) { pen, y in
                pen.text(stars, at: CGPoint(x: margin, y: y + (height - stars.height) / 2))
            }]
        case .dashes:
            return [Block(height: height) { pen, y in
                pen.stroke(Shapes.line(from: CGPoint(x: margin, y: y + height / 2), to: CGPoint(x: CGFloat(width) - margin, y: y + height / 2)),
                           width: 3, dash: [10, 7])
            }]
        case .scissors:
            // Ciseaux du système (les polices du site n'ont pas ce signe), puis pointillés.
            let scissors = LaidText("✂︎", spec: TextSpec(font: CTFontCreateUIFontForLanguage(.system, 28, nil)
                ?? BobineFont.specialElite.ctFont(size: 28), balance: false), maxWidth: inner)
            return [Block(height: height) { pen, y in
                pen.text(scissors, at: CGPoint(x: margin, y: y + (height - scissors.height) / 2))
                let start = margin + scissors.usedWidth + 6
                pen.stroke(Shapes.line(from: CGPoint(x: start, y: y + height / 2), to: CGPoint(x: CGFloat(width) - margin, y: y + height / 2)),
                           width: 2, dash: [6, 5])
            }]
        }
    }

    // MARK: Outils

    /// Texte posé à la marge gauche (centré dans la largeur utile si demandé).
    static func textBlock(_ laid: LaidText) -> Block {
        Block(height: laid.height) { pen, y in pen.text(laid, at: CGPoint(x: margin, y: y)) }
    }

    /// Toute la bande : les tickets bout à bout, dans l'ordre d'impression.
    public static func strip(_ tickets: [Bitmap]) -> Bitmap? {
        Bitmap.stacked(tickets)
    }
}

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
