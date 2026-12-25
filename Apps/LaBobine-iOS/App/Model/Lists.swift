import Foundation

/// Collections de pseudos proposés aux invités, chacune avec sa part « un brin transgressive » (à couper s'il y a des enfants).
enum NameCollection: String, CaseIterable, Identifiable {
    case christmas, yearRound

    var id: Self { self }

    var label: String {
        switch self {
        case .christmas: "Noël"
        case .yearRound: "Toute l'année"
        }
    }

    /// Noël du 1er décembre au 6 janvier, comme les stickers du site.
    static func suggested(on date: Date = .now) -> NameCollection {
        let day = Calendar.current.dateComponents([.month, .day], from: date)
        return day.month == 12 || (day.month == 1 && (day.day ?? 31) <= 6) ? .christmas : .yearRound
    }

    func names(cheeky: Bool) -> [String] {
        cheeky ? base + self.cheeky : base
    }

    private var base: [String] {
        switch self {
        case .christmas: [
            "Sapin Méchant", "Dinde Rancunière", "Bûche Périmée", "Huître Dépressive",
            "Boule Fêlée", "Guirlande au Bout du Rouleau", "Marron Glacial", "Chaussette Orpheline",
            "Santon Viré de la Crèche", "Bonhomme de Neige en Sursis", "Foie Gras Végan", "Père Fouettard Retraité",
            "Elfe Service", "Hotte Dog", "Hotte Couture", "Chapon Rouge",
            "Pain d’Épices Girls", "Sucre d’Orge et Préjugés", "Renne des Neiges", "Renne-Claude",
            "Jean-Bûche", "Bûche Lightyear", "Sapin de Mie", "Gui Mauve",
            "Houx Là Là", "Elfe-Made Man", "Boule de Nerfs", "Truffe Officielle",
            "Dindon de la Farce", "Traîneau Pressé", "Vin Chaud Devant", "Père Noël Intérimaire",
        ]
        case .yearRound: [
            "Capitaine Raclette", "Duchesse Fondue", "Baron Paillettes", "Agent Mojito",
            "La Licorne Masquée", "Professeur Guirlande", "Mamie Turbo", "Le Yéti Poli",
            "Comtesse Clémentine", "Docteur Disco", "Lord Marron", "Miss Tartiflette",
            "Sir Croissant", "Madame Confetti", "Le Pingouin Chic", "Général Bretzel",
            "Princesse Chouquette", "Inspecteur Gruyère", "Tonton Ukulélé", "La Fée Clochette-Pop",
            "Monsieur Moustache", "Vicomte Vinaigrette", "Super Mamie", "Le Loup Gentil",
            "Amiral Crêpe", "Reine des Bulles", "Chevalier Cornichon", "Baronne Bulle",
            "Docteur Paillasson", "Captain Kazoo", "Mademoiselle Meringue", "Le Grand Zébu",
        ]
        }
    }

    /// Ton : une première lecture innocente, le double sens arrive après (« Boule Fêlée ») ; jamais cru.
    private var cheeky: [String] {
        switch self {
        case .christmas: [
            "Santon Pas Très Catholique", "Chapon Nostalgique", "Guirlande Allumée", "Bûche Bien Roulée",
            "Papillote Vite Déballée", "Huître Peu Farouche", "Renne Qui Découche", "Mère Noël Enfin Seule",
            "Clémentine Non Traitée", "Roi Mage Mal Accompagné", "Ange Un Peu Déchu", "Ça Sent le Sapin",
        ]
        case .yearRound: [
            "Ministre de l’Apéro", "Tante à Héritage", "Témoin Peu Fiable", "Voisine Bien Renseignée",
            "Célibataire par Intermittence", "Cousin par Erreur", "Champion du Slow", "Brebis Galante",
        ]
        }
    }

    /// Tous les pseudos proposés, toutes collections confondues (pour les distinguer de ceux ajoutés à la main).
    static let everything = Set(allCases.flatMap { $0.names(cheeky: true) })
}

/// Deux pseudos sont les mêmes sans tenir compte des accents, des majuscules ni de la ponctuation
/// (même règle que `private.name_key` dans la base).
enum NameKey {
    static func of(_ name: String) -> String {
        let folded = name.decomposedStringWithCompatibilityMapping
            .replacing(/[\u{300}-\u{36F}]/.matchingSemantics(.unicodeScalar), with: "").lowercased()
            .replacing("œ", with: "oe").replacing("æ", with: "ae")
        let key = folded.filter { !$0.isWhitespace && !$0.isPunctuation }
        return key.isEmpty ? name.trimmingCharacters(in: .whitespaces).lowercased() : key
    }
}

enum MessageSuggestions {
    /// Quelques messages prêts par défaut.
    static let presets = [
        "Santé à tous !", "Qui a fini le fromage ?", "Une chanson, vite !",
        "Meilleure soirée de l’année", "Ce moment mérite une photo",
    ]
}

/// Code court de la soirée : NOEL-26, ANNIV-27… (mot du nom + deux chiffres).
enum PartyCode {
    static let pattern = /^[A-Z0-9][A-Z0-9-]{2,15}$/

    static func suggest(from name: String) -> String {
        let folded = name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR")).uppercased()
        let ignored: Set = ["LA", "LE", "LES", "DE", "DU", "DES", "CHEZ", "ET", "A", "AU", "AUX", "L", "D", "UN", "UNE"]
        let words = folded.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        let word = words.first { !ignored.contains($0) && $0.count >= 3 } ?? words.first ?? "FETE"
        let stem = String(word.prefix(8))
        return "\(stem.count >= 3 ? stem : "FETE")-\(Int.random(in: 10 ... 99))"
    }

    static func isValid(_ code: String) -> Bool {
        code.wholeMatch(of: pattern) != nil
    }

    /// Ce que tape l'organisateur : capitales, sans accents ni espaces.
    static func normalize(_ raw: String) -> String {
        raw.folding(options: .diacriticInsensitive, locale: nil).uppercased()
            .replacing(" ", with: "-")
            .filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
    }
}

/// Liste collée (maquette App_Import) : CSV, colonne de tableur, virgules ou lignes.
enum ListImport {
    enum Kind { case names, messages }

    struct Item: Identifiable, Hashable {
        var id: String { label.lowercased() }
        let label: String
        let duplicate: Bool
    }

    struct Result {
        let items: [Item]
        let detected: String
        var newItems: [String] { items.filter { !$0.duplicate }.map(\.label) }
        var duplicates: Int { items.filter(\.duplicate).count }
    }

    static func parse(_ raw: String, kind: Kind, existing: [String]) -> Result {
        let lines = raw.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        var parts: [String]
        let detected: String
        switch kind {
        case .messages:
            // Un message peut contenir des virgules : une ligne = un message.
            parts = lines
            detected = "Messages : une ligne = un message (les virgules sont gardées)"
        case .names:
            let hasSeparator = raw.contains(where: { $0 == "," || $0 == ";" || $0 == "\t" })
            parts = hasSeparator ? lines.flatMap { $0.split(whereSeparator: { $0 == "," || $0 == ";" || $0 == "\t" }).map(String.init) } : lines
            detected = hasSeparator ? "Séparateurs détectés : retours à la ligne, virgules et points-virgules" : "Un élément par ligne"
        }
        let quotes = CharacterSet(charactersIn: "\"'«»“”").union(.whitespaces)
        parts = parts.map { $0.trimmingCharacters(in: quotes) }.filter { !$0.isEmpty }

        let known = Set(existing.map { $0.lowercased() })
        var seen = Set<String>()
        var items: [Item] = []
        for label in parts {
            let key = label.lowercased()
            guard seen.insert(key).inserted else { continue }
            items.append(Item(label: String(label.prefix(kind == .names ? 40 : 120)), duplicate: known.contains(key)))
        }
        return Result(items: items, detected: detected)
    }
}
