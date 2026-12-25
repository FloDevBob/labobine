import BobineModel
import Foundation
import Observation
import Supabase

/// Accès à Supabase pour l'organisateur : connexion par lien magique, soirées, envois, photos.
/// Les tables sont protégées par la RLS : l'organisateur ne voit que ses propres soirées.
@Observable
final class Backend {
    enum AuthState: Equatable {
        case unknown
        case signedOut
        case signedIn(userID: UUID, email: String?)
    }

    private(set) var auth: AuthState = .unknown
    let client: SupabaseClient
    /// Adresse du site invités (le QR code y mène, avec `?e=CODE`).
    let siteURL: URL

    static let authCallback = URL(string: "labobine://auth-callback")!

    init() {
        let info = Bundle.main.infoDictionary ?? [:]
        let url = URL(string: info["SupabaseURL"] as? String ?? "") ?? URL(string: "http://127.0.0.1:54321")!
        let key = info["SupabaseKey"] as? String ?? ""
        siteURL = URL(string: info["SiteURL"] as? String ?? "") ?? URL(string: "https://flodevbob.github.io/labobine/")!
        client = SupabaseClient(
            supabaseURL: url,
            supabaseKey: key,
            options: .init(auth: .init(redirectToURL: Self.authCallback, flowType: .pkce, emitLocalSessionAsInitialSession: true))
        )
        Task { await watchAuth() }
    }

    var userID: UUID? {
        if case .signedIn(let id, _) = auth { id } else { nil }
    }

    // MARK: Connexion

    private func watchAuth() async {
        // Une session locale même périmée compte : le SDK la rafraîchit et émettra un nouvel état.
        for await (_, session) in client.auth.authStateChanges {
            if let session, !session.user.isAnonymous {
                auth = .signedIn(userID: session.user.id, email: session.user.email)
            } else {
                auth = .signedOut
            }
        }
    }

    /// Envoie le lien magique. Il ramène dans l'app (labobine://auth-callback).
    func sendMagicLink(to email: String) async throws {
        try await client.auth.signInWithOTP(email: email.trimmingCharacters(in: .whitespacesAndNewlines), redirectTo: Self.authCallback)
    }

    /// Retour du lien magique.
    func handle(_ url: URL) async throws {
        _ = try await client.auth.session(from: url)
    }

    func signOut() async {
        try? await client.auth.signOut()
    }

    // MARK: Soirées

    func parties() async throws -> [Party] {
        guard let userID else { return [] }
        return try await client.from("parties").select()
            .eq("owner", value: userID)
            .order("created_at", ascending: false)
            .execute().value
    }

    /// Crée la soirée, ses noms et ses messages prêts.
    func create(_ draft: PartyDraft) async throws -> Party {
        guard let userID else { throw BackendError.signedOut }
        let party = Party(code: draft.code, name: draft.name.trimmingCharacters(in: .whitespaces), owner: userID, settings: draft.settings)
        do {
            try await client.from("parties").insert(party).execute()
        } catch let error as PostgrestError where error.code == "23505" {
            throw BackendError.codeTaken
        }
        try await addNames(draft.names, party: party.id)
        try await replacePresets(draft.presets, party: party.id)
        return party
    }

    func update(_ party: Party) async throws {
        try await client.from("parties")
            .update(PartyUpdate(name: party.name, status: party.status, settings: party.settings))
            .eq("id", value: party.id)
            .execute()
    }

    func setStatus(_ status: Party.Status, party: UUID) async throws {
        try await client.from("parties").update(["status": status.rawValue]).eq("id", value: party).execute()
    }

    func names(party: UUID) async throws -> [NameRow] {
        try await client.from("party_names").select().eq("party_id", value: party).order("name").execute().value
    }

    func presets(party: UUID) async throws -> [String] {
        let rows: [PresetRow] = try await client.from("party_presets").select().eq("party_id", value: party).order("position").execute().value
        return rows.map(\.text)
    }

    /// Retire un pseudo encore libre (sans effet si un invité vient de le prendre).
    func removeFreeName(_ name: String, party: UUID) async throws {
        try await client.from("party_names").delete().eq("party_id", value: party).eq("name", value: name)
            .is("claimed_by", value: nil).execute()
    }

    /// Ajoute les noms absents ; ceux qui existent déjà, même écrits autrement, sont ignorés par la base.
    func addNames(_ names: [String], party: UUID) async throws {
        let rows = names.map { NameRow(partyID: party, name: $0, claimedBy: nil) }
        guard !rows.isEmpty else { return }
        try await client.from("party_names").upsert(rows, onConflict: "party_id,name", ignoreDuplicates: true).execute()
    }

    func replacePresets(_ presets: [String], party: UUID) async throws {
        try await client.from("party_presets").delete().eq("party_id", value: party).execute()
        let rows = presets.enumerated().map { PresetRow(partyID: party, text: $0.element, position: $0.offset) }
        guard !rows.isEmpty else { return }
        try await client.from("party_presets").insert(rows).execute()
    }

    // MARK: Envois

    func submissions(party: UUID) async throws -> [Submission] {
        try await client.from("submissions").select()
            .eq("party_id", value: party)
            .neq("status", value: Submission.Status.removed.rawValue)
            .order("created_at", ascending: true)
            .execute().value
    }

    func setStatus(_ status: Submission.Status, submission: UUID) async throws {
        let printedAt: Date? = status == .printed ? .now : nil
        try await client.from("submissions")
            .update(SubmissionStatusUpdate(status: status, printedAt: printedAt))
            .eq("id", value: submission)
            .execute()
    }

    func photo(at path: String) async throws -> Data {
        try await client.storage.from("photos").download(path: path)
    }

    /// Fin de soirée : efface en ligne toutes les photos et tous les envois, puis ferme la soirée
    /// (les invités ne peuvent plus envoyer). La soirée, ses noms et ses messages prêts restent.
    /// Les photos d'abord : si le réseau coupe en route, on peut relancer sans rien laisser derrière.
    func endParty(_ party: UUID) async throws {
        let bucket = client.storage.from("photos")
        let options = SearchOptions(limit: 1000)
        // Rangement : party_id/uid_invité/photo.jpg (un dossier par invité).
        var paths: [String] = []
        for folder in try await bucket.list(path: party.uuidString, options: options) {
            let prefix = "\(party.uuidString)/\(folder.name)"
            if folder.id == nil {
                paths += try await bucket.list(path: prefix, options: options).map { "\(prefix)/\($0.name)" }
            } else {
                paths.append(prefix)
            }
        }
        for start in stride(from: 0, to: paths.count, by: 100) {
            _ = try await bucket.remove(paths: Array(paths[start ..< min(start + 100, paths.count)]))
        }
        try await client.from("submissions").delete().eq("party_id", value: party).execute()
        try await setStatus(.closed, party: party)
    }

    /// Nouvelles insertions dans `submissions` pour cette soirée (la RLS ne laisse passer que les siennes).
    /// Le flux ne porte pas les envois eux-mêmes : à chaque signal, on relit la liste (plus robuste).
    func submissionInserts(party: UUID) -> (channel: RealtimeChannelV2, stream: AsyncStream<Void>) {
        let channel = client.channel("submissions-\(party.uuidString)")
        let inserts = channel.postgresChange(InsertAction.self, schema: "public", table: "submissions",
                                             filter: .eq("party_id", value: party))
        let stream = AsyncStream<Void> { continuation in
            let task = Task {
                for await _ in inserts { continuation.yield() }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
        return (channel, stream)
    }
}

enum BackendError: LocalizedError {
    case signedOut
    case codeTaken

    var errorDescription: String? {
        switch self {
        case .signedOut: "Connecte-toi d'abord."
        case .codeTaken: "Ce code est déjà utilisé par une autre soirée. Choisis-en un autre."
        }
    }
}

// MARK: - Lignes des tables

struct NameRow: Codable, Hashable {
    var partyID: UUID
    var name: String
    var claimedBy: UUID?

    enum CodingKeys: String, CodingKey {
        case partyID = "party_id"
        case name
        case claimedBy = "claimed_by"
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(partyID, forKey: .partyID)
        try container.encode(name, forKey: .name)
    }
}

struct PresetRow: Codable {
    var partyID: UUID
    var text: String
    var position: Int

    enum CodingKeys: String, CodingKey {
        case partyID = "party_id"
        case text, position
    }
}

struct PartyUpdate: Encodable {
    var name: String
    var status: Party.Status
    var settings: Party.Settings
}

struct SubmissionStatusUpdate: Encodable {
    var status: Submission.Status
    var printedAt: Date?

    enum CodingKeys: String, CodingKey {
        case status
        case printedAt = "printed_at"
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(status, forKey: .status)
        if let printedAt { try container.encode(printedAt, forKey: .printedAt) }
    }
}

/// Soirée en cours de création.
struct PartyDraft {
    var name = ""
    var code = ""
    var names: [String] = []
    var presets: [String] = []
    var settings = Party.Settings()
}
