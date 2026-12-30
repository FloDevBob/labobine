import BobineModel
import BobinePrinter
import BobineRender
import CoreGraphics
import Foundation
import ImageIO
import Observation
import Supabase

/// Une soirée en direct : reçoit les envois (temps réel + relecture régulière) et les imprime un par un,
/// en bandeau continu (ni avance ni marque de fin entre deux envois).
@Observable
final class LiveParty {
    private(set) var party: Party
    /// Envois non retirés, du plus ancien au plus récent.
    private(set) var submissions: [Submission] = []
    /// Envoi en cours d'impression.
    private(set) var current: Submission?
    private(set) var lastError: String?
    private(set) var isLoading = true
    /// Envois validés par l'hôte (si « Valider avant impression » est activé).
    private(set) var approved: Set<UUID> = []

    /// Envois demandés par l'hôte (« Imprimer maintenant ») : ils passent devant, même en pause.
    private(set) var requested: Set<UUID> = []

    @ObservationIgnored private let backend: Backend
    @ObservationIgnored private let printer: PrinterBLE
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []
    @ObservationIgnored private var channel: RealtimeChannelV2?
    /// Tickets imprimés, gardés pour l'image de la bande.
    @ObservationIgnored let strip: StripStore

    init(party: Party, backend: Backend, printer: PrinterBLE) {
        self.party = party
        self.backend = backend
        self.printer = printer
        strip = StripStore(party: party.id)
    }

    var paused: Bool { party.status == .paused }

    /// En attente, dans l'ordre d'arrivée.
    var queue: [Submission] {
        submissions.filter { $0.status == .queued || $0.status == .printing }
    }

    /// Déjà imprimés, du plus récent au plus ancien.
    var printed: [Submission] {
        submissions.filter { $0.status == .printed }.sorted { ($0.printedAt ?? $0.createdAt) > ($1.printedAt ?? $1.createdAt) }
    }

    func needsApproval(_ submission: Submission) -> Bool {
        party.settings.requireValidation && !approved.contains(submission.id)
    }

    // MARK: Cycle de vie

    func start() {
        guard tasks.isEmpty else { return }
        tasks.append(Task { await refresh() })
        // Temps réel : chaque nouvel envoi déclenche une relecture.
        let (channel, inserts) = backend.submissionInserts(party: party.id)
        self.channel = channel
        tasks.append(Task {
            try? await channel.subscribeWithError()
            for await _ in inserts { await refresh() }
        })
        // Filet de sécurité si le temps réel décroche (4G, veille…).
        tasks.append(Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15))
                await refresh()
            }
        })
        // Boucle d'impression.
        tasks.append(Task {
            while !Task.isCancelled {
                await printNextIfPossible()
                try? await Task.sleep(for: .seconds(1))
            }
        })
    }

    func stop() {
        tasks.forEach { $0.cancel() }
        tasks.removeAll()
        if let channel { Task { await channel.unsubscribe() } }
        channel = nil
    }

    func refresh() async {
        do {
            var fresh = try await backend.submissions(party: party.id)
            // Un envoi resté « printing » (app fermée en pleine impression) repasse en file, sauf celui en cours.
            for index in fresh.indices where fresh[index].status == .printing && fresh[index].id != current?.id {
                fresh[index].status = .queued
            }
            submissions = fresh
            lastError = nil
        } catch {
            lastError = "Connexion au serveur difficile. Nouvel essai dans un instant."
        }
        isLoading = false
    }

    // MARK: Actions de l'hôte

    func togglePause() async {
        let status: Party.Status = paused ? .open : .paused
        party.status = status
        try? await backend.setStatus(status, party: party.id)
    }

    func setRequireValidation(_ on: Bool) async {
        party.settings.requireValidation = on
        try? await backend.update(party)
    }

    func setSeparator(_ separator: Separator) async {
        party.settings.separator = separator
        try? await backend.update(party)
    }

    /// Sort dès que l'imprimante est libre, avant les autres, sans lever la pause. Vaut aussi validation.
    func printNow(_ submission: Submission) {
        approved.insert(submission.id)
        requested.insert(submission.id)
    }

    /// Le ticket tel qu'il sortira (même rendu que l'impression) ; rien n'est imprimé.
    func previewTicket(_ submission: Submission) async -> CGImage? {
        await render(submission).flatMap { Raster.preview($0) }
    }

    func remove(_ submission: Submission) async {
        submissions.removeAll { $0.id == submission.id }
        requested.remove(submission.id)
        try? await backend.setStatus(.removed, submission: submission.id)
    }

    /// Fin de soirée : tout est effacé en ligne et la soirée est fermée. La bande reste sur l'iPhone.
    func end() async throws {
        try await backend.endParty(party.id)
        party.status = .closed
        submissions = []
    }

    /// Nombre d'invités différents qui ont envoyé quelque chose.
    var guestCount: Int { Set(submissions.map(\.author)).count }

    /// Ticket d'ouverture : QR code vers le site, avec le code de la soirée.
    @discardableResult
    func printQRTicket() async -> Bool {
        guard let url = qrURL,
              let ticket = TicketRender.qrTicket(partyName: party.name, code: party.code, url: url, siteLabel: siteLabel) else { return false }
        return await printAndKeep(ticket)
    }

    func printHostMessage(_ text: String) async -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        return await printAndKeep(TicketRender.hostMessage(trimmed, separator: party.settings.separator))
    }

    /// Imprime un ticket à la suite de la bande et, une fois sorti, le garde pour l'image de la bande.
    private func printAndKeep(_ ticket: Bitmap) async -> Bool {
        let ok = await printer.print(ticket, settings: .ribbon)
        if ok {
            let strip = strip
            Task.detached(priority: .utility) { try? strip.append(ticket) }
        }
        return ok
    }

    func feedPaper() {
        printer.feedPaper(dots: 120)
    }

    var qrURL: URL? {
        var components = URLComponents(url: backend.siteURL, resolvingAgainstBaseURL: false)
        components?.queryItems = [URLQueryItem(name: "e", value: party.code)]
        return components?.url
    }

    var siteLabel: String {
        let host = backend.siteURL.host() ?? ""
        let path = backend.siteURL.path().trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return path.isEmpty ? host : "\(host)/\(path)"
    }

    // MARK: Impression

    private func printNextIfPossible() async {
        guard party.status != .closed, current == nil, printer.isReady, !printer.isSending, !printer.isPrinting else { return }
        guard let next = queue.first(where: { requested.contains($0.id) })
            ?? (paused ? nil : queue.first { !needsApproval($0) }) else { return }
        current = next
        defer { current = nil }
        mark(next.id, .printing)
        try? await backend.setStatus(.printing, submission: next.id)

        guard let ticket = await render(next) else {
            lastError = "La photo de \(next.authorName) n'a pas pu être chargée. Nouvel essai bientôt."
            mark(next.id, .queued)
            try? await backend.setStatus(.queued, submission: next.id)
            try? await Task.sleep(for: .seconds(5))
            return
        }
        let ok = await printAndKeep(ticket)
        if ok {
            mark(next.id, .printed)
            requested.remove(next.id)
            try? await backend.setStatus(.printed, submission: next.id)
        } else {
            // Liaison coupée en route : on le réimprimera après la reconnexion.
            mark(next.id, .queued)
            try? await backend.setStatus(.queued, submission: next.id)
            lastError = "L'impression de \(next.authorName) a été interrompue. Elle reprendra à la reconnexion."
            try? await Task.sleep(for: .seconds(3))
        }
    }

    private func mark(_ id: UUID, _ status: Submission.Status) {
        guard let index = submissions.firstIndex(where: { $0.id == id }) else { return }
        submissions[index].status = status
        if status == .printed { submissions[index].printedAt = .now }
    }

    func footer(for submission: Submission) -> TicketFooter {
        TicketFooter(
            name: submission.authorName,
            time: party.settings.showTime ? submission.createdAt.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)) : nil,
            separator: party.settings.separator
        )
    }

    /// Rendu du ticket hors du fil principal (une photo prend quelques dixièmes de seconde).
    private func render(_ submission: Submission) async -> Bitmap? {
        let footer = footer(for: submission)
        switch submission.kind {
        case .text:
            return await Self.renderText(submission.text ?? "", style: submission.style ?? TextStyle(), footer: footer)
        case .photo:
            guard let path = submission.photoPath, let data = try? await backend.photo(at: path) else { return nil }
            return await Self.renderPhoto(data, layout: submission.layout ?? .full, caption: submission.caption, footer: footer)
        case .sticker:
            return await Self.renderSticker(submission.sticker ?? "", caption: submission.caption, footer: footer)
        }
    }

    @concurrent
    private static func renderText(_ text: String, style: TextStyle, footer: TicketFooter) async -> Bitmap {
        TicketRender.text(text, style: style, footer: footer)
    }

    @concurrent
    private static func renderSticker(_ id: String, caption: String?, footer: TicketFooter) async -> Bitmap {
        TicketRender.sticker(id, caption: caption, footer: footer)
    }

    @concurrent
    private static func renderPhoto(_ data: Data, layout: PhotoLayout, caption: String?, footer: TicketFooter) async -> Bitmap? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        return TicketRender.photo(image, layout: layout, caption: caption, footer: footer)
    }
}

extension Submission {
    /// Résumé d'une ligne pour les listes de l'app.
    var preview: String {
        switch kind {
        case .text: text ?? ""
        case .photo: caption.map { "Photo · « \($0) »" } ?? "Photo"
        case .sticker: "Sticker \(sticker ?? "")" + (caption.map { " · « \($0) »" } ?? "")
        }
    }
}
