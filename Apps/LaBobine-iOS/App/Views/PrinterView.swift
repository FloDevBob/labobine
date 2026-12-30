import BobineModel
import BobinePrinter
import BobineRender
import SwiftUI

/// Choisir et connecter l'imprimante (ne pas l'appairer dans Réglages › Bluetooth).
struct PrinterView: View {
    @Environment(PrinterBLE.self) private var printer
    @Environment(\.dismiss) private var dismiss
    @State private var comparing = false

    var body: some View {
        @Bindable var printer = printer
        NavigationStack {
            List {
                Section {
                    PrinterSummaryRow()
                    if printer.isReady {
                        LabeledContent("Modèle", value: printer.model ?? "—")
                        LabeledContent("Rythme d'envoi", value: printer.usesPrinterPace ? "donné par l'imprimante" : "fixe")
                        Button(printer.isPrinting ? "Impression en cours…" : "Imprimer un ticket d'essai") {
                            Task { await printSample() }
                        }
                        .disabled(printer.isSending || printer.isPrinting)
                        Button("Comparer les réglages de noir") { Task { await compareSettings() } }
                            .disabled(printer.isSending || printer.isPrinting || comparing)
                        Button("Sortir le papier") { printer.feedPaper(dots: 120) }
                        ShareLink("Partager le journal", item: printer.logText)
                        Button("Déconnecter", role: .destructive) { printer.disconnect() }
                    }
                }

                Section {
                    if !printer.bluetoothOn {
                        Label("Bluetooth éteint, ou accès refusé à La Bobine : Réglages › La Bobine › Bluetooth.", systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.orange)
                    } else if printer.visibleDevices.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Aucune imprimante trouvée pour l'instant.").font(.headline)
                            Text("Vérifie qu'elle est allumée et tout près. Si elle est connectée ailleurs (Réglages › Bluetooth, l'app Fichero, un Mac), déconnecte-la ou oublie-la là-bas : une imprimante déjà connectée ne se montre plus.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                    ForEach(printer.visibleDevices) { device in
                        Button {
                            printer.connect(device)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Label(device.name, systemImage: device.isLikelyPrinter ? "printer" : "dot.radiowaves.right")
                                    if device.alreadyConnected {
                                        Text("Déjà connectée à l'iPhone").font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                if printer.connectedID == device.id {
                                    Image(systemName: "checkmark").foregroundStyle(Palette.accent)
                                }
                            }
                        }
                        .disabled(printer.connectedID != nil)
                    }
                    Toggle("Afficher tous les appareils", isOn: $printer.showAll)
                } header: {
                    HStack {
                        Text("Imprimantes à proximité")
                        Spacer()
                        if printer.isScanning { ProgressView() }
                    }
                } footer: {
                    Text("Allume l'imprimante. Ne l'appaire pas dans Réglages › Bluetooth : La Bobine s'y connecte toute seule, et s'y reconnectera ensuite automatiquement.")
                }
            }
            .navigationTitle("Imprimante")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") { dismiss() }
                }
            }
            .onAppear { if printer.connectedID == nil { printer.startScan() } }
            .onDisappear { printer.stopScan() }
        }
    }

    /// La même bande avec chaque réglage connu de cette imprimante. Finit sur le réglage habituel (noir 2).
    private func compareSettings() async {
        comparing = true
        defer { comparing = false }
        var strips: [(String, JobSettings)] = (0 ... 2).map { level in
            ("Noir \(level)", JobSettings(family: .lujiang, density: UInt8(level), continuous: true))
        }
        strips.append(("Noir 2, rouleau", JobSettings(family: .lujiang, density: 2, paper: .continuous, continuous: true)))
        for (name, settings) in strips {
            guard await printer.print(TicketRender.settingSample(name), settings: settings) else { return }
            printer.ask(.density) // la réponse va dans le journal
            try? await Task.sleep(for: .milliseconds(600))
        }
        printer.feedPaper(dots: 120)
    }

    /// Ticket d'essai, puis assez de papier pour le découper.
    private func printSample() async {
        let time = Date.now.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
        let ticket = TicketRender.sampleTicket(footer: TicketFooter(name: "Boule Fêlée", time: time, separator: .scissors))
        if await printer.print(ticket, settings: .ribbon) { printer.feedPaper(dots: 120) }
    }
}
