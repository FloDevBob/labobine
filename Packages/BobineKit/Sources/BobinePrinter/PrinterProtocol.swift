import Foundation
import BobineModel

// Protocole des imprimantes du SDK « LuckPrinter » (Lujiang / Luck Jingle, AiYin / Fichero D11…).
// Référence : github.com/0xMH/fichero-printer, docs/PROTOCOL.md.
// Toutes les commandes commencent par 10 FF ; l'image passe en ESC/POS « GS v 0 » (1 bit, 1 = noir).

/// Famille de fabricant : elle décide des commandes d'activation et d'arrêt de l'impression.
/// Avec la mauvaise paire, l'imprimante accepte les données… et n'imprime rien.
nonisolated public enum PrinterFamily: String, CaseIterable, Identifiable, Sendable {
    case lujiang
    case aiyin

    public var id: Self { self }

    public var title: String {
        switch self {
        case .lujiang: "Lujiang (Luck Jingle)"
        case .aiyin: "AiYin (Fichero D11)"
        }
    }

    public var enable: [UInt8] {
        switch self {
        case .lujiang: [0x10, 0xFF, 0xF1, 0x03]
        case .aiyin: [0x10, 0xFF, 0xFE, 0x01]
        }
    }

    public var stop: [UInt8] {
        switch self {
        case .lujiang: [0x10, 0xFF, 0xF1, 0x45]
        case .aiyin: [0x10, 0xFF, 0xFE, 0x45]
        }
    }
}

nonisolated public enum PaperType: UInt8, CaseIterable, Identifiable, Sendable {
    case gap = 0
    case blackMark = 1
    case continuous = 2

    public var id: Self { self }

    public var title: String {
        switch self {
        case .gap: "Étiquettes (avec espace)"
        case .blackMark: "Marque noire"
        case .continuous: "Rouleau continu"
        }
    }
}

/// Questions qu'on peut poser à l'imprimante.
nonisolated public enum InfoQuery: String, CaseIterable, Identifiable, Sendable {
    case model, firmware, serial, battery, status, shutdown, density, all

    public var id: Self { self }

    public var title: String {
        switch self {
        case .model: "Modèle"
        case .firmware: "Firmware"
        case .serial: "N° de série"
        case .battery: "Batterie"
        case .status: "État"
        case .shutdown: "Veille"
        case .density: "Noir"
        case .all: "Tout"
        }
    }

    public var bytes: [UInt8] {
        switch self {
        case .model: [0x10, 0xFF, 0x20, 0xF0]
        case .firmware: [0x10, 0xFF, 0x20, 0xF1]
        case .serial: [0x10, 0xFF, 0x20, 0xF2]
        case .battery: [0x10, 0xFF, 0x50, 0xF1]
        case .status: [0x10, 0xFF, 0x40]
        case .shutdown: [0x10, 0xFF, 0x13]
        case .density: [0x10, 0xFF, 0x11]
        case .all: [0x10, 0xFF, 0x70]
        }
    }
}

nonisolated public enum Command {
    /// 0 légère, 1 moyenne, 2 foncée.
    public static func density(_ level: UInt8) -> [UInt8] { [0x10, 0xFF, 0x10, 0x00, level] }
    public static func paper(_ type: PaperType) -> [UInt8] { [0x10, 0xFF, 0x84, type.rawValue] }
    /// Réveil : 12 octets nuls.
    public static let wake = [UInt8](repeating: 0, count: 12)
    /// En-tête « GS v 0 » : largeur en octets, hauteur en lignes (petit-boutiste).
    public static func rasterHeader(widthBytes: Int, height: Int) -> [UInt8] {
        [0x1D, 0x76, 0x30, 0x00,
         UInt8(widthBytes & 0xFF), UInt8((widthBytes >> 8) & 0xFF),
         UInt8(height & 0xFF), UInt8((height >> 8) & 0xFF)]
    }
    /// Avance le papier de n points (8 points ≈ 1 mm à 203 dpi).
    public static func feed(dots: UInt8) -> [UInt8] { [0x1B, 0x4A, dots] }
    /// Marque « dernière page » des imprimantes Lujiang (d'après TiMini-Print).
    public static let markLast: [UInt8] = [0x1B, 0xBB, 0xBB]
    /// Mise en veille automatique, en minutes (gros-boutiste).
    public static func setShutdown(minutes: Int) -> [UInt8] {
        [0x10, 0xFF, 0x12, UInt8((minutes >> 8) & 0xFF), UInt8(minutes & 0xFF)]
    }
}

/// Rythme d'envoi en Bluetooth. L'imprimante n'a qu'une petite mémoire tampon :
/// trop vite, elle sature, imprime une bande puis coupe la liaison.
nonisolated public enum TransferSpeed: String, CaseIterable, Identifiable, Sendable {
    case safe, normal, fast
    /// L'imprimante donne le rythme (crédits du canal FF03) ; à défaut, 100 octets / 40 ms.
    case auto

    public var id: Self { self }

    public var title: String {
        switch self {
        case .safe: "Lente (la plus sûre)"
        case .normal: "Normale"
        case .fast: "Rapide"
        case .auto: "Automatique"
        }
    }

    /// Octets par paquet.
    public var chunkSize: Int {
        switch self {
        case .safe: 20
        case .normal: 60
        case .fast: 180
        case .auto: 100
        }
    }

    /// Ne jamais utiliser `.fast` pendant une soirée sans l'avoir testé (voir docs/PROTOCOLE.md).
    /// Pause entre deux paquets.
    public var delay: Duration {
        switch self {
        case .safe: .milliseconds(50)
        case .normal: .milliseconds(30)
        case .fast: .milliseconds(15)
        case .auto: .milliseconds(40)
        }
    }

    /// Débit approximatif, pour estimer la durée d'une impression.
    public var bytesPerSecond: Int {
        switch self {
        case .safe: 400
        case .normal: 2000
        case .fast: 12000
        case .auto: 3800
        }
    }
}

/// Droits d'écriture accordés par l'imprimante sur FF03 : `01 n` ajoute n paquets, `02 n` fixe leur taille maximale.
/// Essayé sur la Crafts&Co le 30 décembre 2026 : c'est le rythme qui imprime le mieux.
nonisolated struct WriteCredits: Sendable, Equatable {
    /// Paquets accordés moins paquets envoyés (négatif si on a écrit sans attendre).
    private(set) var balance = 0
    /// Vrai dès que l'imprimante a accordé au moins un paquet.
    private(set) var isActive = false
    private(set) var payloadLimit = 182

    mutating func receive(_ bytes: [UInt8]) {
        if bytes.count == 3, bytes[0] == 0x02 {
            setLimit(Int(bytes[1]) | Int(bytes[2]) << 8)
            return
        }
        var index = 0
        while index + 1 < bytes.count {
            let value = Int(bytes[index + 1])
            switch bytes[index] {
            case 0x01 where value > 0:
                balance += value
                isActive = true
            case 0x02: setLimit(value)
            default: return
            }
            index += 2
        }
    }

    mutating func packetSent() {
        if isActive { balance -= 1 }
    }

    private mutating func setLimit(_ value: Int) {
        if value > 0 { payloadLimit = value }
    }
}

/// Reconnaît le « OK » (ou 0xAA) de fin d'impression. L'imprimante répond aussi « OK » au réglage de densité ;
/// celui de fin arrive environ 0,3 s après le dernier octet de l'image, avant la commande d'arrêt.
nonisolated struct PrintConfirmation: Sendable, Equatable {
    /// Position, dans les octets envoyés, de la fin de l'image.
    var imageEnd = Int.max
    private(set) var imageSent = false

    init(imageEnd: Int = .max) { self.imageEnd = imageEnd }

    mutating func sent(total: Int) {
        if total >= imageEnd { imageSent = true }
    }

    static func isOK(_ bytes: [UInt8]) -> Bool {
        bytes.first == 0xAA || Hex.readable(bytes).hasPrefix("OK")
    }
}

/// Incident signalé par l'imprimante sur FF01 (`FF xx`), d'après le SDK du fabricant : le ticket n'est pas sorti entier.
nonisolated enum PrinterFault: Sendable, Equatable {
    case noPaper, coverOpen, overheated

    /// Batterie faible (`FF 04`) exclue : elle n'empêche pas forcément d'imprimer.
    init?(_ bytes: [UInt8]) {
        guard bytes.count == 2, bytes[0] == 0xFF else { return nil }
        switch bytes[1] {
        case 0x01: self = .noPaper
        case 0x02: self = .coverOpen
        case 0x03, 0x13: self = .overheated
        default: return nil
        }
    }

    var title: String {
        switch self {
        case .noPaper: "plus de papier"
        case .coverOpen: "capot ouvert"
        case .overheated: "surchauffe"
        }
    }
}

/// Une étape d'envoi : des octets, ou une pause pour laisser l'imprimante digérer.
nonisolated public enum JobPart: Sendable, Equatable {
    case bytes([UInt8])
    case pause(Duration)
}

/// Octet d'état renvoyé par 10 FF 40.
nonisolated public struct PrinterStatus: Sendable, Equatable {
    public let raw: UInt8

    public init(raw: UInt8) { self.raw = raw }

    public var printing: Bool { raw & 0x01 != 0 }
    public var coverOpen: Bool { raw & 0x02 != 0 }
    public var noPaper: Bool { raw & 0x04 != 0 }
    public var lowBattery: Bool { raw & 0x08 != 0 }
    public var overheated: Bool { raw & 0x10 != 0 || raw & 0x40 != 0 }
    public var charging: Bool { raw & 0x20 != 0 }

    public var summary: String {
        var flags: [String] = []
        if printing { flags.append("impression en cours") }
        if coverOpen { flags.append("capot ouvert") }
        if noPaper { flags.append("plus de papier") }
        if lowBattery { flags.append("batterie faible") }
        if overheated { flags.append("surchauffe") }
        if charging { flags.append("en charge") }
        return flags.isEmpty ? "prête" : flags.joined(separator: ", ")
    }
}

nonisolated public struct JobSettings: Sendable, Equatable {
    public var family: PrinterFamily
    public var density: UInt8?
    public var paper: PaperType?
    public var feedDots: UInt8
    /// Bandeau continu : ni avance ni marque de fin, les impressions s'enchaînent sans blanc.
    public var continuous = false

    public init(family: PrinterFamily = .lujiang, density: UInt8? = nil, paper: PaperType? = nil,
                feedDots: UInt8 = 0, continuous: Bool = false) {
        self.family = family
        self.density = density
        self.paper = paper
        self.feedDots = feedDots
        self.continuous = continuous
    }

    /// Réglage de La Bobine : noir de l'app officielle (2), bandeau continu, ni avance ni marque de fin entre deux envois.
    public static let ribbon = JobSettings(family: .lujiang, density: 2, continuous: true)
}

nonisolated public enum PrintJob {
    /// Séquence Lujiang/AiYin avec les pauses mesurées par fichero-printer et TiMini-Print.
    public static func parts(for bitmap: Bitmap, settings: JobSettings) -> [JobPart] {
        var parts: [JobPart] = []
        if let density = settings.density { parts += [.bytes(Command.density(density)), .pause(.milliseconds(100))] }
        if let paper = settings.paper { parts += [.bytes(Command.paper(paper)), .pause(.milliseconds(50))] }
        parts += [.bytes(Command.wake), .pause(.milliseconds(50))]
        parts += [.bytes(settings.family.enable), .pause(.milliseconds(50))]

        // Une seule image (jusqu'à 65 535 lignes, soit plus de 8 m de papier).
        var raster: [UInt8] = []
        var y = 0
        while y < bitmap.height {
            let rows = min(0xFFFF, bitmap.height - y)
            let start = y * bitmap.widthBytes
            raster += Command.rasterHeader(widthBytes: bitmap.widthBytes, height: rows)
            raster += bitmap.data[start ..< start + rows * bitmap.widthBytes]
            y += rows
        }
        parts.append(.bytes(raster))
        if settings.family == .lujiang, !settings.continuous { parts.append(.bytes(Command.markLast)) }
        parts.append(.pause(.milliseconds(500)))
        if settings.feedDots > 0, !settings.continuous { parts += [.bytes(Command.feed(dots: settings.feedDots)), .pause(.milliseconds(300))] }
        parts.append(.bytes(settings.family.stop))
        return parts
    }

    /// Nombre d'octets de la séquence jusqu'à la fin de l'image comprise.
    static func imageEnd(in parts: [JobPart]) -> Int {
        let image = parts.lastIndex { part in
            if case .bytes(let bytes) = part { bytes.starts(with: [0x1D, 0x76, 0x30]) } else { false }
        }
        return bytes(of: Array(parts[...(image ?? parts.count - 1)])).count
    }

    /// Tous les octets d'une séquence, pauses retirées (pour les tests et le journal).
    public static func bytes(of parts: [JobPart]) -> [UInt8] {
        parts.flatMap { part -> [UInt8] in
            if case .bytes(let bytes) = part { bytes } else { [] }
        }
    }
}

nonisolated public enum Hex {
    public static func string(_ bytes: [UInt8]) -> String {
        bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
    }

    /// Texte d'une réponse (modèle, firmware…), sans les octets de remplissage.
    public static func text(_ bytes: [UInt8]) -> String {
        let printable = bytes.filter { $0 >= 0x20 && $0 < 0x7F }
        let text = String(decoding: printable, as: UTF8.self).trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? string(bytes) : text
    }

    /// Texte lisible s'il y en a (réponses ASCII de l'imprimante), sinon chaîne vide.
    public static func readable(_ bytes: [UInt8]) -> String {
        let printable = bytes.filter { $0 >= 0x20 && $0 < 0x7F }
        guard printable.count >= 2, printable.count * 2 >= bytes.count else { return "" }
        return String(decoding: printable, as: UTF8.self)
    }
}
