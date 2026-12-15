import Foundation

/// Noms « incroyables » proposés par défaut (bouton Suggestions).
enum NameSuggestions {
    static let all = [
        "Capitaine Raclette", "Duchesse Fondue", "Baron Paillettes", "Agent Mojito",
        "La Licorne Masquée", "Professeur Guirlande", "Mamie Turbo", "Le Yéti Poli",
        "Comtesse Clémentine", "Docteur Disco", "Lord Marron", "Miss Tartiflette",
        "Sir Croissant", "Madame Confetti", "Le Pingouin Chic", "Général Bretzel",
        "Princesse Chouquette", "Inspecteur Gruyère", "Tonton Ukulélé", "La Fée Clochette-Pop",
        "Monsieur Moustache", "Vicomte Vinaigrette", "Super Mamie", "Le Loup Gentil",
        "Amiral Crêpe", "Reine des Bulles", "Chevalier Cornichon", "Baronne Bulle",
        "Docteur Paillasson", "Captain Kazoo", "Mademoiselle Meringue", "Le Grand Zébu",
    ]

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
