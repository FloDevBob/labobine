import BobineModel
@testable import BobineRender
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@Suite("Tickets")
struct TicketRenderTests {
    let footer = TicketFooter(name: "Capitaine Raclette", time: "22:41", separator: .stars)

    @Test func texteSurToutELaLargeur() {
        let ticket = TicketRender.text("Santé à tous, et vive la bûche !", footer: footer)
        #expect(ticket.width == 384)
        #expect(ticket.height > 100)
        #expect(ink(ticket) > 0.01)
        snapshot(ticket, "texte")
    }

    @Test func lesTaillesGrandissent() {
        let m = TicketRender.text("Une chanson, vite !", size: .M, footer: footer)
        let xl = TicketRender.text("Une chanson, vite !", size: .XL, footer: footer)
        #expect(xl.height > m.height)
    }

    /// Bandeau continu : le ticket commence sans grand blanc (le texte arrive dans les 30 premières lignes).
    @Test func pasDeBlancEnTete() {
        let ticket = TicketRender.text("Coucou", footer: footer)
        let firstInk = (0 ..< ticket.height).first { y in (0 ..< ticket.width).contains { ticket.isBlack(x: $0, y: y) } }
        #expect((firstInk ?? 999) < 30)
    }

    @Test func sansHeureNiSeparateur() {
        let with = TicketRender.text("Coucou", footer: footer)
        let without = TicketRender.text("Coucou", footer: TicketFooter(name: "Mamie Turbo", time: nil, separator: .none))
        #expect(without.height < with.height)
    }

    @Test func photoTramee() throws {
        let gradient = try #require(gradientImage(width: 768, height: 512))
        let ticket = TicketRender.photo(gradient, caption: "la bûche avant le massacre", footer: footer)
        #expect(ticket.width == 384)
        #expect(ticket.height > 242) // photo 768 × 512 → 364 × 243, + légende + pied
        let ratio = ink(ticket)
        #expect(ratio > 0.2 && ratio < 0.8)
        snapshot(ticket, "photo")
    }

    @Test(arguments: PhotoLayout.allCases)
    func miseEnPage(_ layout: PhotoLayout) throws {
        let image = try #require(portraitImage(width: 600, height: 800))
        let ticket = TicketRender.photo(image, layout: layout, caption: "la bûche avant le massacre", footer: footer)
        #expect(ticket.width == 384)
        #expect(ticket.height > 400)
        let ratio = ink(ticket)
        #expect(ratio > 0.1 && ratio < 0.7)
        snapshot(ticket, "photo-\(layout.rawValue)")
        let sans = TicketRender.photo(image, layout: layout, caption: nil, footer: footer)
        #expect(sans.height < ticket.height)
    }

    /// Une photo en portrait n'est pas recadrée : elle garde son format sur toute la largeur.
    @Test func photoSansRecadrage() throws {
        let portrait = try #require(portraitImage(width: 600, height: 800))
        let paysage = try #require(gradientImage(width: 800, height: 400))
        let haute = TicketRender.photo(portrait, layout: .full, caption: nil, footer: footer)
        let basse = TicketRender.photo(paysage, layout: .full, caption: nil, footer: footer)
        // 364 × 4/3 ≈ 485 contre 364 / 2 = 182 : environ 300 points d'écart.
        #expect(haute.height - basse.height > 290)
    }

    @Test func sticker() {
        let ticket = TicketRender.sticker("saucisse", caption: "Ça va ?", footer: footer)
        #expect(ticket.width == 384)
        #expect(ink(ticket) > 0.03)
        snapshot(ticket, "sticker")
        // Le dessin est centré sur deux tiers de la bande : rien d'imprimé sur les côtés à sa hauteur.
        let y = 60
        #expect(!(0 ..< 64).contains { ticket.isBlack(x: $0, y: y) })
        #expect(!(320 ..< 384).contains { ticket.isBlack(x: $0, y: y) })
        let inconnu = TicketRender.sticker("licorne", caption: nil, footer: footer)
        #expect(inconnu.height > 50)
    }

    @Test func tousLesStickers() {
        for id in ["hourra", "mdr", "love", "wink", "dance", "dodo", "popper", "cheers", "disco", "dinde", "hat", "vinyl",
                   "saucisse", "cornichon", "raclette", "flamant", "dalida", "moustache",
                   "bobjoie", "bobsurprise", "bobrire", "bobrepue", "bobamour", "sapin", "renne", "bonhomme", "buche", "boule",
                   "papillote", "flocon", "clementine", "huitre", "pull", "guirlande", "part"] {
            #expect(TicketRender.stickerImage(id) != nil, "sticker \(id) introuvable")
        }
    }

    @Test func policesEmbarquees() {
        for font in BobineFont.allCases {
            #expect(font.isAvailable, "\(font) introuvable dans le paquet")
        }
        let family = CTFontCopyFamilyName(BobineFont.caveat.ctFont(size: 30)) as String
        #expect(family == "Caveat")
    }

    /// L'épaississement ajoute de l'encre sans toucher aux coupures de lignes.
    @Test func policesFinesEpaissies() {
        let text = "La dinde était un peu sèche, mais le dessert a tout rattrapé"
        func laid(_ thicken: CGFloat) -> LaidText {
            LaidText(text, spec: TextSpec(font: BobineFont.specialElite.ctFont(size: 22), thicken: thicken), maxWidth: TicketRender.inner)
        }
        func ink(_ laid: LaidText) -> Int {
            Scene.render([TicketRender.textBlock(laid)]).data.reduce(0) { $0 + $1.nonzeroBitCount }
        }
        let thin = laid(0), thick = laid(BobineFont.specialElite.thickening)
        #expect(thin.lines.map(\.range.length) == thick.lines.map(\.range.length))
        #expect(thin.usedWidth == thick.usedWidth)
        #expect(Double(ink(thick)) > Double(ink(thin)) * 1.2)
    }

    @Test func ticketDEssai() {
        let ticket = TicketRender.sampleTicket(footer: footer)
        #expect(ticket.width == 384)
        #expect(ticket.height > 500 && ticket.height < 1200) // moins de 15 cm de papier
        snapshot(ticket, "essai")
    }

    /// Retard de chauffe : le noir commence deux lignes plus tôt après du blanc, sans boucher les petits creux.
    @Test func prechauffage() {
        // Colonne 0 : trait en ligne 10, creux de 3 lignes, trait en ligne 14.
        var data = [UInt8](repeating: 0, count: 20)
        data[10] = 0x80
        data[14] = 0x80
        let bitmap = Bitmap(width: 8, height: 20, data: data)
        let text = Scene.preheated(bitmap, mask: [UInt8](repeating: 0, count: 160))
        #expect((0 ..< 20).filter { text.isBlack(x: 0, y: $0) } == [8, 9, 10, 14])
        // QR code et photos : intacts.
        #expect(Scene.preheated(bitmap, mask: [UInt8](repeating: 64, count: 160)).data == data)
        #expect(Scene.preheated(bitmap, mask: [UInt8](repeating: 255, count: 160)).data == data)
    }

    /// Un code long garde son cadre entier dans la largeur imprimable.
    @Test(arguments: ["NOEL-26", "BOURDERI-24"])
    func cadreDuCode(_ code: String) throws {
        let url = try #require(URL(string: "https://example.org/?e=X"))
        let ticket = try #require(TicketRender.qrTicket(partyName: "Test", code: code, url: url, siteLabel: "example.org"))
        // Les côtés du cadre : au moins une colonne noire sur 50 lignes de suite, à gauche et à droite du code.
        func longest(_ x: Int) -> Int {
            var best = 0, run = 0
            for y in ticket.height / 2 ..< ticket.height { run = ticket.isBlack(x: x, y: y) ? run + 1 : 0; best = max(best, run) }
            return best
        }
        let sides = (0 ..< ticket.width).filter { longest($0) >= 50 && ($0 < 100 || $0 > 284) }
        #expect(sides.contains { $0 < 100 } && sides.contains { $0 > 284 })
    }

    /// Rien de petit sur le papier : taille minimale partout.
    @Test func rienDePetit() {
        #expect(CTFontGetSize(TicketRender.label(10)) == TicketRender.minSize)
        #expect(TicketRender.typed(10).size == TicketRender.minSize)
        #expect(CTFontCopyFamilyName(TicketRender.typed(26).font) as String == "Courier Prime")
        for font in TextStyle.Font.allCases {
            for size in [TextStyle.Size.M, .L, .XL] {
                #expect(TicketRender.textSpec(TextStyle(font: font, size: size)).size > TicketRender.minSize)
            }
        }
    }

    /// Comme `text-wrap: balance` sur le site : « Santé à tous, et / vive la bûche ! ».
    @Test func lignesEquilibrees() {
        let laid = LaidText("Santé à tous, et vive la bûche !", spec: TicketRender.textSpec(TextStyle(font: .hand, size: .L)),
                            maxWidth: TicketRender.inner)
        #expect(laid.lines.count == 2)
        let first = laid.lines.first.map { line in
            let string = laid.wordRanges.filter { $0.location < line.range.location + line.range.length }.count
            return string
        }
        #expect(first == 4)
        let widths = laid.lines.map(\.width)
        #expect(abs(widths[0] - widths[1]) < TicketRender.inner / 4)
    }

    @Test(arguments: TextStyle.Font.allCases)
    func polices(_ font: TextStyle.Font) {
        var style = TextStyle(font: font, size: .L)
        style.marks = [2: .circle, 5: .under]
        let ticket = TicketRender.text("Santé à tous, et vive la bûche !", style: style, footer: footer)
        #expect(ticket.width == 384)
        snapshot(ticket, "texte-\(font.rawValue)")
    }

    @Test func marquesDessinees() {
        let plain = TicketRender.text("Qui a fini le fromage ?", style: TextStyle(font: .hand, size: .L), footer: footer)
        let circled = TicketRender.text("Qui a fini le fromage ?", style: TextStyle(font: .hand, size: .L, marks: [4: .circle]), footer: footer)
        let under = TicketRender.text("Qui a fini le fromage ?", style: TextStyle(font: .hand, size: .L, marks: [4: .under]), footer: footer)
        #expect(plain.height == circled.height)
        #expect(ink(circled) > ink(plain))
        #expect(ink(under) > ink(plain))
        // Index hors du texte : ignoré.
        let ghost = TicketRender.text("Qui a fini le fromage ?", style: TextStyle(marks: [42: .circle]), footer: footer)
        #expect(ghost == plain)
    }

    @Test func trameDePoints() {
        let side = 120
        let white = Halftone.render([UInt8](repeating: 255, count: side * side), width: side, height: side)
        let black = Halftone.render([UInt8](repeating: 0, count: side * side), width: side, height: side)
        #expect(white.allSatisfy { $0 == 255 })
        let dark = Double(black.filter { $0 < 128 }.count) / Double(side * side)
        #expect(dark > 0.6)
    }

    @Test(arguments: [Separator.stars, .dashes, .scissors, .none])
    func separateurs(_ separator: Separator) {
        let ticket = TicketRender.text("Cool", style: TextStyle(font: .sans, size: .M), footer: TicketFooter(name: "Docteur Disco", time: "22:46", separator: separator))
        snapshot(ticket, "separateur-\(separator.rawValue)")
        #expect(ticket.width == 384)
    }

    /// Bandeau continu : jamais plus de 3 mm (24 lignes) de blanc d'affilée, quel que soit l'envoi.
    @Test func ticketsResserres() throws {
        let foot = TicketFooter(name: "Mamie Turbo", time: "22:46", separator: .scissors)
        let strip = try #require(TicketRender.strip([
            TicketRender.text("Santé à tous !", footer: foot),
            TicketRender.sticker("saucisse", caption: "Ça va ?", footer: foot),
            TicketRender.sticker("bonhomme", caption: nil, footer: foot),
            TicketRender.text("Qui a fini le fromage ?", style: TextStyle(font: .sans, size: .M), footer: foot),
        ]))
        snapshot(strip, "bande")
        var run = 0, longest = 0
        for y in 0 ..< strip.height {
            run = (0 ..< strip.width).contains { strip.isBlack(x: $0, y: y) } ? 0 : run + 1
            longest = max(longest, run)
        }
        #expect(longest <= 24, "blanc de \(longest) lignes")
    }

    @Test func bande() throws {
        let a = TicketRender.text("Coucou", footer: footer)
        let b = TicketRender.hostMessage("Le gâteau arrive !", separator: .dashes)
        let strip = try #require(TicketRender.strip([a, b]))
        #expect(strip.height == a.height + b.height)
        snapshot(b, "hote")
    }

    /// XL : « Joyeux » sur une ligne, « Noël » sur l'autre.
    @Test(arguments: TextStyle.Font.allCases)
    func tailleXL(_ font: TextStyle.Font) {
        let laid = LaidText("Joyeux Noël", spec: TicketRender.textSpec(TextStyle(font: font, size: .XL)), maxWidth: TicketRender.inner)
        #expect(laid.lines.count == 2)
    }

    @Test func ticketQR() throws {
        let url = try #require(URL(string: "https://flodevbob.github.io/labobine/?e=NOEL-26"))
        let ticket = try #require(TicketRender.qrTicket(partyName: "Noël chez Flo", code: "NOEL-26", url: url, siteLabel: "flodevbob.github.io/labobine"))
        #expect(ticket.width == 384)
        #expect(ticket.height > 400)
        snapshot(ticket, "qr")
    }

    @Test func qrNet() throws {
        let qr = try #require(TicketRender.qrImage("https://flodevbob.github.io/labobine/?e=NOEL-26", size: 260))
        #expect(qr.width == qr.height)
        #expect(qr.width >= 200 && qr.width <= 260)
    }

    // MARK: Outils

    /// Part de points noirs.
    func ink(_ bitmap: Bitmap) -> Double {
        let black = bitmap.data.reduce(0) { $0 + $1.nonzeroBitCount }
        return Double(black) / Double(bitmap.width * bitmap.height)
    }

    /// Image de test : un visage stylisé (disque sombre, yeux clairs) sur un dégradé.
    func portraitImage(width: Int, height: Int) -> CGImage? {
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        for y in 0 ..< height {
            ctx.setFillColor(gray: 0.35 + 0.6 * CGFloat(y) / CGFloat(height), alpha: 1)
            ctx.fill(CGRect(x: 0, y: y, width: width, height: 1))
        }
        ctx.setFillColor(gray: 0.15, alpha: 1)
        ctx.fillEllipse(in: CGRect(x: width / 4, y: height / 4, width: width / 2, height: height / 2))
        ctx.setFillColor(gray: 0.9, alpha: 1)
        ctx.fillEllipse(in: CGRect(x: width * 3 / 8, y: height / 2, width: width / 12, height: width / 12))
        ctx.fillEllipse(in: CGRect(x: width * 9 / 16, y: height / 2, width: width / 12, height: width / 12))
        return ctx.makeImage()
    }

    func gradientImage(width: Int, height: Int) -> CGImage? {
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        for x in 0 ..< width {
            ctx.setFillColor(gray: CGFloat(x) / CGFloat(width), alpha: 1)
            ctx.fill(CGRect(x: x, y: 0, width: 1, height: height))
        }
        return ctx.makeImage()
    }

    /// Avec BOBINE_SNAPSHOTS=<dossier>, enregistre le rendu en PNG pour le regarder.
    func snapshot(_ bitmap: Bitmap, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["BOBINE_SNAPSHOTS"],
              let image = Raster.preview(bitmap) else { return }
        let url = URL(fileURLWithPath: dir).appendingPathComponent("\(name).png")
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(dest, image, nil)
        CGImageDestinationFinalize(dest)
    }
}
