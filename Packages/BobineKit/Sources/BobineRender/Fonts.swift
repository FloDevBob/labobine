import CoreGraphics
import CoreText
import Foundation

/// Polices embarquées : les fichiers WOFF2 du site (paquets Fontsource), pour que l'iPhone
/// coupe les lignes comme l'aperçu. Chaque police a son jeu « latin » et, s'il existe, « latin-ext »
/// en secours (noms avec Ł, Ő…) ; au-delà, CoreText prend une police du système.
public enum BobineFont: String, CaseIterable, Sendable {
    /// Caveat 700 : texte « Manuscrit ».
    case caveat
    /// Bricolage Grotesque, graisse 800 : texte « Sans », légende « Pleine ».
    case bricolage
    /// DM Serif Display : n'est plus proposé aux invités (gardé pour d'éventuels usages).
    case dmSerif
    /// Courier Prime 700 : texte « Machine ».
    case courier
    /// Permanent Marker : légende Polaroid.
    case marker
    /// Special Elite : nom et heure, légende « Points ».
    case specialElite
    /// Bangers : BD.
    case bangers

    var files: [String] {
        switch self {
        case .caveat: ["caveat-latin-700-normal", "caveat-latin-ext-700-normal"]
        case .bricolage: ["bricolage-grotesque-latin-wght-normal", "bricolage-grotesque-latin-ext-wght-normal"]
        case .dmSerif: ["dm-serif-display-latin-400-normal", "dm-serif-display-latin-ext-400-normal"]
        case .courier: ["courier-prime-latin-700-normal", "courier-prime-latin-ext-700-normal"]
        case .marker: ["permanent-marker-latin-400-normal"]
        case .specialElite: ["special-elite-latin-400-normal"]
        case .bangers: ["bangers-latin-400-normal", "bangers-latin-ext-400-normal"]
        }
    }

    /// Épaississement à l'impression, en points : les polices fines perdent leurs traits sur le papier thermique.
    var thickening: CGFloat {
        switch self {
        case .specialElite: 0.9 // au-delà, les « e » se bouchent
        case .caveat: 1
        case .courier: 0.2 // les « e » se bouchent vite
        default: 0
        }
    }

    /// Police variable : graisse imposée (axe `wght`), comme `font-weight` sur le site.
    var weight: Double? {
        self == .bricolage ? 800 : nil
    }

    /// Fichiers lus une fois (des données, partageables entre fils) ; les descripteurs sont créés à la demande.
    private static let fileData: [BobineFont: [Data]] = {
        var result: [BobineFont: [Data]] = [:]
        for font in BobineFont.allCases {
            result[font] = font.files.compactMap { name in
                Bundle.module.url(forResource: name, withExtension: "woff2", subdirectory: "Fonts")
                    .flatMap { try? Data(contentsOf: $0) }
            }
        }
        return result
    }()

    private var descriptors: [CTFontDescriptor] {
        (Self.fileData[self] ?? []).compactMap { CTFontManagerCreateFontDescriptorFromData($0 as CFData) }
    }

    /// La police à `size` points d'impression, ou la police système si le fichier manque.
    /// `weight` ne vaut que pour Bricolage (police variable) : 800 par défaut, comme sur le site.
    public func ctFont(size: CGFloat, weight: Double? = nil) -> CTFont {
        var list = descriptors
        guard !list.isEmpty else {
            return CTFontCreateUIFontForLanguage(.system, size, nil) ?? CTFontCreateWithName("Helvetica" as CFString, size, nil)
        }
        if let weight = weight ?? self.weight {
            let wght = 0x7767_6874 // 'wght'
            list = list.map {
                CTFontDescriptorCreateCopyWithAttributes($0, [kCTFontVariationAttribute: [wght: weight]] as CFDictionary)
            }
        }
        let main = list.removeFirst()
        let descriptor = list.isEmpty ? main : CTFontDescriptorCreateCopyWithAttributes(
            main, [kCTFontCascadeListAttribute: list] as CFDictionary)
        return CTFontCreateWithFontDescriptor(descriptor, size, nil)
    }

    /// Vrai si le fichier de police a bien été trouvé dans le paquet.
    public var isAvailable: Bool { !descriptors.isEmpty }
}
