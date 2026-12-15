import Foundation

/// Un envoi d'invité (table `submissions`).
public struct Submission: Codable, Sendable, Identifiable, Hashable {
    public enum Kind: String, Codable, Sendable {
        case text, photo, sticker
    }

    public enum Status: String, Codable, Sendable {
        case queued, printing, printed, removed
    }

    public var id: UUID
    public var partyID: UUID
    public var author: UUID
    public var authorName: String
    public var kind: Kind
    public var text: String?
    public var style: TextStyle?
    /// Chemin dans le bucket `photos` : `party_id/uid/uuid.jpg`.
    public var photoPath: String?
    public var layout: PhotoLayout?
    public var caption: String?
    /// Identifiant du sticker (liste dans la base : private.sticker_ids).
    public var sticker: String?
    public var status: Status
    public var createdAt: Date
    public var printedAt: Date?

    public init(id: UUID = UUID(), partyID: UUID, author: UUID, authorName: String, kind: Kind,
                text: String? = nil, style: TextStyle? = nil, photoPath: String? = nil,
                layout: PhotoLayout? = nil, caption: String? = nil, sticker: String? = nil, status: Status = .queued,
                createdAt: Date = .now, printedAt: Date? = nil) {
        self.id = id
        self.partyID = partyID
        self.author = author
        self.authorName = authorName
        self.kind = kind
        self.text = text
        self.style = style
        self.photoPath = photoPath
        self.layout = layout
        self.caption = caption
        self.sticker = sticker
        self.status = status
        self.createdAt = createdAt
        self.printedAt = printedAt
    }

    enum CodingKeys: String, CodingKey {
        case id, author, kind, text, style, layout, caption, sticker, status
        case partyID = "party_id"
        case authorName = "author_name"
        case photoPath = "photo_path"
        case createdAt = "created_at"
        case printedAt = "printed_at"
    }
}

/// Mise en forme d'un texte choisie par l'invité.
public struct TextStyle: Codable, Sendable, Hashable {
    public enum Font: String, Codable, Sendable, CaseIterable {
        /// Manuscrit : Caveat 700.
        case hand
        /// Sans : Bricolage Grotesque 800 en capitales.
        case sans
        /// Machine à écrire : Courier Prime 700 (remplace l'ancien « serif »).
        case type
    }

    public enum Size: String, Codable, Sendable, CaseIterable {
        case M, L, XL
    }

    public enum Mark: String, Codable, Sendable {
        /// Mot entouré (ellipse irrégulière).
        case circle
        /// Mot souligné (trait ondulé).
        case under
    }

    public var font: Font
    public var size: Size
    /// Marques par index de mot (0 = premier mot).
    public var marks: [Int: Mark]

    public init(font: Font = .hand, size: Size = .L, marks: [Int: Mark] = [:]) {
        self.font = font
        self.size = size
        self.marks = marks
    }

    // En JSON, les index de mots sont des clés texte : {"2": "circle"}.
    enum CodingKeys: String, CodingKey { case font, size, marks }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // Les envois faits avant l'arrivée de « Machine » disaient « serif ».
        let rawFont = try container.decodeIfPresent(String.self, forKey: .font) ?? "hand"
        font = rawFont == "serif" ? .type : Font(rawValue: rawFont) ?? .hand
        size = try container.decodeIfPresent(Size.self, forKey: .size) ?? .L
        let raw = try container.decodeIfPresent([String: Mark].self, forKey: .marks) ?? [:]
        marks = Dictionary(uniqueKeysWithValues: raw.compactMap { key, value in Int(key).map { ($0, value) } })
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(font, forKey: .font)
        try container.encode(size, forKey: .size)
        try container.encode(Dictionary(uniqueKeysWithValues: marks.map { (String($0.key), $0.value) }), forKey: .marks)
    }
}

/// Mise en page d'une photo.
public enum PhotoLayout: String, Codable, Sendable, CaseIterable {
    case full, comic, points
    /// Avis de recherche : « RECHERCHÉ·E », la photo, « pour : légende », la récompense.
    case wanted
    /// N'est plus proposé (imprimé comme « full ») ; reste lisible pour les anciens envois.
    case polaroid
}
