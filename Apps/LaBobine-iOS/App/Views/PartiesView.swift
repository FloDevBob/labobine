import BobineModel
import BobinePrinter
import SwiftUI

/// Accueil de l'organisateur : ses soirées, la création d'une nouvelle, l'imprimante.
struct PartiesView: View {
    @Environment(Backend.self) private var backend
    @Environment(PrinterBLE.self) private var printer
    @State private var parties: [Party] = []
    @State private var loading = true
    @State private var error: String?
    @State private var creating = false
    @State private var showPrinter = false
    @State private var path: [Party] = []

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section {
                    Button { showPrinter = true } label: {
                        PrinterSummaryRow()
                    }
                    .foregroundStyle(.primary)
                }

                Section("Soirées") {
                    if parties.isEmpty, !loading {
                        ContentUnavailableView {
                            Label("Pas encore de soirée", systemImage: "party.popper")
                        } description: {
                            Text("Crée ta première soirée : noms, messages prêts, puis le ticket QR à poser près de l'imprimante.")
                        } actions: {
                            Button("Nouvelle soirée") { creating = true }
                                .buttonStyle(.glassProminent)
                        }
                    }
                    ForEach(parties) { party in
                        NavigationLink(value: party) {
                            PartyRow(party: party)
                        }
                    }
                }
                if let error {
                    Text(error).foregroundStyle(.red)
                }
            }
            .navigationTitle("La Bobine")
            .navigationDestination(for: Party.self) { party in
                LiveView(party: party)
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { creating = true } label: {
                        Label("Nouvelle soirée", systemImage: "plus")
                    }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        if case .signedIn(_, let email?) = backend.auth {
                            Text(email)
                        }
                        Button("Se déconnecter", role: .destructive) {
                            Task { await backend.signOut() }
                        }
                    } label: {
                        Label("Compte", systemImage: "person.crop.circle")
                    }
                }
            }
            .refreshable { await load() }
            .task { await load() }
            .sheet(isPresented: $creating) {
                NewPartyView { party in
                    parties.insert(party, at: 0)
                    path = [party]
                }
            }
            .sheet(isPresented: $showPrinter) {
                PrinterView()
            }
        }
    }

    private func load() async {
        do {
            parties = try await backend.parties()
            error = nil
        } catch {
            self.error = "Impossible de charger les soirées. Vérifie ta connexion."
        }
        loading = false
    }
}

private struct PartyRow: View {
    let party: Party

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(party.name).font(.headline)
            HStack(spacing: 6) {
                Text(party.code).font(.subheadline.monospaced())
                Text("·").foregroundStyle(.secondary)
                Text(party.createdAt, format: .dateTime.day().month(.wide).year())
                    .foregroundStyle(.secondary)
                if party.status == .closed {
                    Text("Terminée").font(.caption.bold()).foregroundStyle(.secondary)
                }
            }
            .font(.subheadline)
        }
        .padding(.vertical, 2)
    }
}

/// Ligne « imprimante » : nom, état, batterie.
struct PrinterSummaryRow: View {
    @Environment(PrinterBLE.self) private var printer

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "printer.fill")
                .font(.title3)
                .frame(width: 42, height: 42)
                .background(printer.isReady ? Palette.mint : Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12))
                // Encre sur la menthe ; sur le gris système, la couleur de texte du mode courant.
                .foregroundStyle(printer.isReady ? AnyShapeStyle(Palette.ink) : AnyShapeStyle(.primary))
            VStack(alignment: .leading, spacing: 2) {
                Text(printer.connectedName ?? "Imprimante").font(.headline)
                Text(statusText).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            if let level = printer.batteryLevel, printer.isReady {
                Label("\(level) %", systemImage: level <= 20 ? "battery.25percent" : "battery.75percent")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(level <= 15 ? .red : .secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var statusText: String {
        if !printer.bluetoothOn { return "Bluetooth éteint ou non autorisé" }
        if printer.isReady {
            if let status = printer.status, status.noPaper { return "Connectée · plus de papier !" }
            if let status = printer.status, status.coverOpen { return "Connectée · capot ouvert" }
            return printer.isSending ? "Impression en cours…" : "Connectée · prête"
        }
        if printer.connectedID != nil { return "Connexion…" }
        return "Non connectée · toucher pour choisir"
    }
}
