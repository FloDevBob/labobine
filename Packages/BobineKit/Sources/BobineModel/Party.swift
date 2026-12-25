import Foundation

// Types partagés, calqués sur les tables Supabase (voir docs/PLAN.md § 2).
// Les clés JSON sont en snake_case, comme les colonnes.

/// Une soirée (table `parties`).
public struct Party: Codable, Sendable, Identifiable, Hashable {
    public enum Status: String, Codable, Sendable {
        case open, paused, closed
    }

    public struct Settings: Codable, Sendable, Hashable {
        /// Délai minimum entre deux envois d'un même invité, en secondes.
        public var minDelaySeconds: Int
        /// Heure imprimée sous chaque envoi.
        public var showTime: Bool
        public var separator: Separator
        /// Validation par l'hôte avant impression (désactivée par défaut).
        public var requireValidation: Bool

        public init(minDelaySeconds: Int = 30, showTime: Bool = true, separator: Separator = .scissors, requireValidation: Bool = false) {
            self.minDelaySeconds = minDelaySeconds
            self.showTime = showTime
            self.separator = separator
            self.requireValidation = requireValidation
        }

        enum CodingKeys: String, CodingKey {
            case minDelaySeconds = "min_delay_s"
            case showTime = "show_time"
            case separator
            case requireValidation = "require_validation"
        }
    }

    public var id: UUID
    /// Code court saisi par les invités, ex. `NOEL-26`.
    public var code: String
    public var name: String
    public var owner: UUID
    public var status: Status
    public var settings: Settings
    public var createdAt: Date

    public init(id: UUID = UUID(), code: String, name: String, owner: UUID, status: Status = .open,
                settings: Settings = .init(), createdAt: Date = .now) {
        self.id = id
        self.code = code
        self.name = name
        self.owner = owner
        self.status = status
        self.settings = settings
        self.createdAt = createdAt
    }

    enum CodingKeys: String, CodingKey {
        case id, code, name, owner, status, settings
        case createdAt = "created_at"
    }
}

/// Séparateur imprimé entre deux envois.
public enum Separator: String, Codable, Sendable, CaseIterable {
    case scissors, dashes, stars, none
}
