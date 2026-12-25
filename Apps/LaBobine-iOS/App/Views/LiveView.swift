import BobineModel
import BobinePrinter
import SwiftUI
import UIKit

/// Soirée en direct (maquette App_Direct) : imprimante, pause, file d'attente, déjà imprimés.
struct LiveView: View {
    let party: Party

    @Environment(Backend.self) private var backend
    @Environment(PrinterBLE.self) private var printer
    @State private var live: LiveParty?
    @State private var showPrinter = false
    @State private var hostMessage = ""
    @State private var writingHostMessage = false
    @State private var notice: String?
    @State private var askedForQR = false
    @State private var showStrip = false
    @State private var showNames = false
    @State private var previewed: Submission?

    var body: some View {
        Group {
            if let live {
                content(live)
            } else {
                ProgressView()
            }
        }
        .navigationTitle(party.name)
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Label("En direct", systemImage: "circle.fill")
                    .labelStyle(LiveBadgeStyle())
            }
        }
        .task {
            // Au retour de l'écran de la bande, on garde la même soirée en direct.
            let live = self.live ?? LiveParty(party: party, backend: backend, printer: printer)
            self.live = live
            live.start()
        }
        .onAppear {
            // Pendant la soirée, l'iPhone reste allumé et l'app au premier plan (branché sur secteur).
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear {
            // L'écran de la bande se pose par-dessus : l'impression continue pendant qu'on la relit.
            guard !showStrip else { return }
            UIApplication.shared.isIdleTimerDisabled = false
            live?.stop()
        }
        .navigationDestination(isPresented: $showStrip) {
            if let live { StripView(live: live) }
        }
        .sheet(isPresented: $showPrinter) { PrinterView() }
        .sheet(isPresented: $showNames) { NamesView(party: party) }
        .sheet(item: $previewed) { submission in
            if let live { TicketPreviewView(live: live, submission: submission) }
        }
        .alert("Message de l'hôte", isPresented: $writingHostMessage) {
            TextField("Votre message", text: $hostMessage)
            Button("Imprimer") {
                let text = hostMessage
                hostMessage = ""
                Task { await run("Message imprimé.") { await live?.printHostMessage(text) ?? false } }
            }
            Button("Annuler", role: .cancel) { hostMessage = "" }
        } message: {
            Text("Il s'imprime tout de suite, à la suite de la bande.")
        }
    }

    @ViewBuilder
    private func content(_ live: LiveParty) -> some View {
        List {
            Section {
                Text("Code **\(live.party.code)** · créée le \(live.party.createdAt.formatted(.dateTime.day().month().hour().minute()))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))
            }

            if let url = live.qrURL {
                Section {
                    PartyLinkRow(party: live.party, url: url) { message in
                        Task { await run(message) { true } }
                    }
                } header: {
                    Text("Lien pour les invités")
                } footer: {
                    Text("À envoyer dans le groupe WhatsApp de la soirée : il ouvre le site directement sur la bonne soirée.")
                }
            }

            printerSection(live)

            Section {
                HStack(spacing: 10) {
                    ActionTile(title: "Réimprimer le QR", symbol: "qrcode", color: Palette.lemon) {
                        Task { await run("Ticket QR imprimé.") { await live.printQRTicket() } }
                    }
                    ActionTile(title: "Sortir le papier", symbol: "arrow.down.to.line", color: Palette.coral) {
                        live.feedPaper()
                    }
                    ActionTile(title: "Message de l'hôte", symbol: "text.bubble", color: Palette.lilac) {
                        writingHostMessage = true
                    }
                }
                .disabled(!printer.isReady)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            } footer: {
                if !printer.isReady { Text("Connecte l'imprimante pour utiliser ces actions.") }
            }

            Section {
                if live.queue.isEmpty {
                    Text(live.isLoading ? "Chargement…" : "Rien en attente, tout est imprimé.")
                        .foregroundStyle(.secondary)
                }
                ForEach(live.queue) { submission in
                    QueueRow(submission: submission, isPrinting: live.current?.id == submission.id,
                             isRequested: live.requested.contains(submission.id),
                             waitsForHost: live.paused || live.needsApproval(submission),
                             open: { previewed = submission }) {
                        live.printNow(submission)
                    }
                    .swipeActions {
                        if live.current?.id != submission.id {
                            Button("Retirer", role: .destructive) { Task { await live.remove(submission) } }
                        }
                    }
                }
            } header: {
                Text("File d'attente · \(live.queue.count)")
            } footer: {
                if !live.queue.isEmpty { Text("Touche un envoi pour voir son ticket. Glisse vers la gauche pour le retirer.") }
            }

            Section("Déjà imprimé · \(live.printed.count)") {
                if live.printed.isEmpty {
                    Text("Le premier ticket arrive bientôt…").foregroundStyle(.secondary)
                }
                ForEach(live.printed.prefix(30)) { submission in
                    HStack(alignment: .firstTextBaseline) {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.accent)
                        Text("**\(submission.authorName)** — \(preview(submission))").lineLimit(2)
                        Spacer()
                        Text(submission.createdAt, format: .dateTime.hour().minute())
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    .font(.subheadline)
                }
            }

            Section {
                Button { showNames = true } label: {
                    Label("Pseudos des invités", systemImage: "theatermasks")
                }
            } footer: {
                Text("Voir ceux qui sont pris, en ajouter ou en retirer.")
            }

            Section {
                Toggle("Valider avant impression", isOn: Binding(
                    get: { live.party.settings.requireValidation },
                    set: { on in Task { await live.setRequireValidation(on) } }
                ))
                Picker("Séparateur", selection: Binding(
                    get: { live.party.settings.separator },
                    set: { separator in Task { await live.setSeparator(separator) } }
                )) {
                    ForEach(Separator.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                LabeledContent("Un envoi par invité", value: live.party.settings.minDelaySeconds == 0
                    ? "sans limite" : "toutes les \(live.party.settings.minDelaySeconds) s")
            }

            Section {
                Button {
                    showStrip = true
                } label: {
                    Label(live.party.status == .closed ? "La bande · soirée terminée" : "Fin de soirée : la bande",
                          systemImage: "scroll")
                }
            } footer: {
                Text("Relire toute la bande, l'enregistrer, puis effacer la soirée en ligne.")
            }

            if let error = live.lastError {
                Section { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
            }
        }
        .refreshable { await live.refresh() }
        .overlay(alignment: .bottom) {
            if let notice {
                Text(notice)
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .glassEffect()
                    .padding(.bottom, 12)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .task(id: printer.isReady && !live.isLoading) {
            // À l'ouverture d'une soirée toute neuve, on propose le ticket QR dès que l'imprimante est prête.
            guard printer.isReady, !askedForQR, live.submissions.isEmpty, !live.isLoading,
                  Date.now.timeIntervalSince(live.party.createdAt) < 600 else { return }
            askedForQR = true
            await run("Ticket QR imprimé : pose-le près de l'imprimante.") { await live.printQRTicket() }
        }
    }

    @ViewBuilder
    private func printerSection(_ live: LiveParty) -> some View {
        Section {
            Button { showPrinter = true } label: { PrinterSummaryRow() }
                .foregroundStyle(.primary)
            if let current = live.current {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Imprime \(current.kind == .photo ? "la photo" : current.kind == .sticker ? "le sticker" : "le mot") de **\(current.authorName)**")
                        .font(.subheadline)
                    ProgressView(value: printer.progress ?? 0)
                        .tint(Palette.coral)
                }
            }
            Button {
                Task { await live.togglePause() }
            } label: {
                Label(live.paused ? "Reprendre l'impression" : "Mettre en pause",
                      systemImage: live.paused ? "play.fill" : "pause.fill")
                    .frame(maxWidth: .infinity, minHeight: 30)
                    .font(.headline)
            }
            .buttonStyle(.glassProminent)
            .tint(live.paused ? Palette.mint : Color(.systemGray5))
            .foregroundStyle(live.paused ? AnyShapeStyle(Palette.ink) : AnyShapeStyle(.primary))
            if live.paused {
                Text("Les envois continuent d'arriver et attendent dans la file.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func preview(_ submission: Submission) -> String {
        submission.preview
    }

    private func run(_ success: String, _ action: () async -> Bool) async {
        let ok = await action()
        withAnimation { notice = ok ? success : "L'imprimante n'est pas prête." }
        try? await Task.sleep(for: .seconds(3))
        withAnimation { notice = nil }
    }
}

private struct QueueRow: View {
    let submission: Submission
    let isPrinting: Bool
    let isRequested: Bool
    /// En pause ou à valider : l'envoi ne partira pas tout seul.
    let waitsForHost: Bool
    var open: () -> Void
    var printNow: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: open) { summary }
                .buttonStyle(.plain)
                .accessibilityHint("Affiche l'aperçu du ticket")
            if isPrinting {
                ProgressView()
            } else if isRequested {
                Text("Va sortir").font(.subheadline).foregroundStyle(.secondary)
            } else if waitsForHost {
                Button("Imprimer", action: printNow)
                    .buttonStyle(.bordered)
                    .tint(Palette.accent)
            }
        }
    }

    private var summary: some View {
        HStack(spacing: 12) {
            Image(systemName: submission.kind == .photo ? "camera.fill" : submission.kind == .sticker ? "face.smiling" : "text.alignleft")
                .frame(width: 38, height: 38)
                .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(submission.authorName).font(.subheadline.weight(.semibold))
                    Text("· \(submission.createdAt.formatted(.dateTime.hour().minute()))")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                Text(submission.preview)
                    .font(.subheadline)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }
}

private struct ActionTile: View {
    let title: String
    let symbol: String
    let color: Color
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            TileLabel(title: title, symbol: symbol, color: color)
        }
        .buttonStyle(TileButtonStyle())
    }
}

/// Contenu d'une tuile, avec sa couleur dans les deux modes :
/// - clair : carré de couleur vive, icône encre ;
/// - sombre : carré teinté sombre (la couleur à 24 % sur le fond), icône dans la couleur vive.
/// Désactivée (imprimante pas prête), la tuile garde ses couleurs sans transparence
/// (une couleur vive à moitié transparente devenait terne en mode sombre) ; seul le titre passe en secondaire.
private struct TileLabel: View {
    let title: String
    let symbol: String
    let color: Color
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dark = colorScheme == .dark
        VStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .frame(width: 38, height: 38)
                .background(dark ? color.opacity(0.24) : color, in: RoundedRectangle(cornerRadius: 12))
                .overlay {
                    if dark { RoundedRectangle(cornerRadius: 12).strokeBorder(color.opacity(0.55), lineWidth: 1) }
                }
                .foregroundStyle(dark ? color : Palette.ink)
            Text(title)
                .font(.caption.weight(.semibold))
                .multilineTextAlignment(.center)
                .foregroundStyle(isEnabled ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
        }
        .frame(maxWidth: .infinity, minHeight: 92)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }
}

/// Pas d'atténuation automatique : TileLabel gère lui-même l'état désactivé.
private struct TileButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

/// Pastille « En direct » avec voyant menthe.
private struct LiveBadgeStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon
                .font(.system(size: 8))
                .foregroundStyle(Palette.accent)
                .symbolEffect(.pulse)
            configuration.title
                .font(.subheadline.weight(.semibold))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Palette.mint.opacity(0.35), in: Capsule())
    }
}

/// Lien du site pour cette soirée : à copier ou à envoyer (WhatsApp, Messages…).
private struct PartyLinkRow: View {
    let party: Party
    let url: URL
    var copied: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(url.absoluteString)
                .font(.callout.monospaced())
                .textSelection(.enabled)
                .lineLimit(2)
            HStack(spacing: 10) {
                ShareLink(item: url, subject: Text(party.name),
                          message: Text("Rejoins « \(party.name) » sur La Bobine : tes mots et tes photos s'impriment en direct !")) {
                    Label("Envoyer", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity, minHeight: 30)
                }
                .buttonStyle(.glassProminent)
                .tint(Palette.mint)
                .foregroundStyle(Palette.ink)
                Button {
                    UIPasteboard.general.url = url
                    copied("Lien copié.")
                } label: {
                    Label("Copier", systemImage: "doc.on.doc")
                        .frame(maxWidth: .infinity, minHeight: 30)
                }
                .buttonStyle(.glass)
                .foregroundStyle(.primary)
            }
            .font(.subheadline.weight(.semibold))
        }
        .padding(.vertical, 4)
    }
}
