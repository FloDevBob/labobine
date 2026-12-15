import BobineModel
import BobinePrinter
import BobineRender
import SwiftUI

/// Choisir et connecter l'imprimante (ne pas l'appairer dans Réglages › Bluetooth).
struct PrinterView: View {
    @Environment(PrinterBLE.self) private var printer
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var printer = printer
        NavigationStack {
            List {
                Section {
                    PrinterSummaryRow()
                    if printer.isReady {
                        LabeledContent("Modèle", value: printer.model ?? "—")
                        Button("Imprimer une page de test") {
                            if let page = testPage() { printer.printBitmap(page, settings: .ribbon) }
                        }
                        Button("Sortir le papier") { printer.feedPaper(dots: 120) }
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

                Section("Vitesse d'envoi") {
                    Picker("Vitesse", selection: $printer.speed) {
                        // « Rapide » n'est pas proposée : elle fait couper l'imprimante (docs/PROTOCOLE.md).
                        Text("Lente (la plus sûre)").tag(TransferSpeed.safe)
                        Text("Normale").tag(TransferSpeed.normal)
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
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

    private func testPage() -> Bitmap? {
        Raster.testPage(greeting: "Bonjour la Bobine !").map { Raster.bitmap(from: $0, dithering: false) }
    }
}
