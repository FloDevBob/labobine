import AppKit
import BobinePrinter
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @State private var ble = PrinterBLE()
    @State private var studio = Studio()
    @State private var importing = false

    var body: some View {
        NavigationSplitView {
            DeviceSidebar(ble: ble)
                .navigationSplitViewColumnWidth(min: 240, ideal: 280)
        } detail: {
            VSplitView {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        InfoSection(ble: ble)
                        PrintSection(ble: ble, studio: studio, importing: $importing)
                    }
                    .padding(20)
                }
                .frame(minHeight: 360)
                LogView(ble: ble)
                    .frame(minHeight: 140)
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.image]) { result in
            if case .success(let url) = result { studio.loadImage(from: url) }
        }
    }
}

// MARK: - Appareils

struct DeviceSidebar: View {
    @Bindable var ble: PrinterBLE

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Label(ble.statusText, systemImage: ble.bluetoothOn ? "dot.radiowaves.left.and.right" : "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
                Button(ble.isScanning ? "Arrêter" : "Rechercher") {
                    if ble.isScanning { ble.stopScan() } else { ble.startScan() }
                }
                .disabled(!ble.bluetoothOn)
            }
            .padding(12)

            List(ble.visibleDevices) { device in
                HStack {
                    Image(systemName: device.isLikelyPrinter ? "printer.fill" : "dot.radiowaves.right")
                        .foregroundStyle(device.isLikelyPrinter ? Color.accentColor : Color.secondary)
                    VStack(alignment: .leading) {
                        Text(device.name).fontWeight(device.isLikelyPrinter ? .semibold : .regular)
                        Text("\(device.rssi) dBm").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if ble.connectedID == device.id {
                        Button("Déconnecter") { ble.disconnect() }
                    } else {
                        Button("Connecter") { ble.connect(device) }
                            .disabled(ble.connectedID != nil)
                    }
                }
            }
            .overlay {
                if ble.visibleDevices.isEmpty {
                    ContentUnavailableView(
                        "Aucune imprimante",
                        systemImage: "printer",
                        description: Text("Allumez l'imprimante puis lancez la recherche.")
                    )
                }
            }

            if ble.connectedName != nil {
                PrinterCard(ble: ble)
                    .padding(.horizontal, 12)
            }

            Toggle("Afficher tous les appareils", isOn: $ble.showAll)
                .padding(12)
        }
    }
}

// MARK: - Fiche imprimante

struct PrinterCard: View {
    let ble: PrinterBLE

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(ble.connectedName ?? "Imprimante").font(.headline)
                    Spacer()
                    if let level = ble.batteryLevel {
                        Label("\(level) %", systemImage: batterySymbol(level))
                            .labelStyle(.titleAndIcon)
                            .foregroundStyle(level <= 15 ? Color.red : Color.primary)
                            .help(ble.status?.charging == true ? "En charge" : "Batterie")
                    }
                }
                row("Modèle", ble.model)
                row("Firmware", ble.firmware)
                row("État", ble.status?.summary)
                HStack {
                    Text("Veille").foregroundStyle(.secondary)
                    Spacer()
                    Menu(ble.shutdownMinutes.map { "\($0) min" } ?? "—") {
                        ForEach([10, 20, 30, 60], id: \.self) { minutes in
                            Button("\(minutes) min") { ble.setShutdown(minutes: minutes) }
                        }
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .disabled(!ble.isReady || ble.isSending)
                }
                .font(.callout)
                Button("Actualiser") { ble.fetchInfo() }
                    .disabled(!ble.isReady || ble.isSending)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func row(_ title: String, _ value: String?) -> some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Text(value ?? "—").lineLimit(1).truncationMode(.middle).textSelection(.enabled)
        }
        .font(.callout)
    }

    private func batterySymbol(_ level: Int) -> String {
        if ble.status?.charging == true { return "battery.100percent.bolt" }
        switch level {
        case 88...: return "battery.100percent"
        case 63...: return "battery.75percent"
        case 38...: return "battery.50percent"
        case 13...: return "battery.25percent"
        default: return "battery.0percent"
        }
    }
}

// MARK: - Infos

struct InfoSection: View {
    let ble: PrinterBLE

    var body: some View {
        GroupBox("Infos imprimante") {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    ForEach(InfoQuery.allCases) { query in
                        Button(query.title) { ble.ask(query) }
                    }
                }
                if !ble.channelDescription.isEmpty {
                    Text(ble.channelDescription)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                if let response = ble.lastResponse {
                    Text("Dernière réponse : \(response)")
                        .font(.callout.monospaced())
                        .textSelection(.enabled)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(6)
        }
        .disabled(!ble.isReady || ble.isSending)
    }
}

// MARK: - Impression

struct PrintSection: View {
    @Bindable var ble: PrinterBLE
    @Bindable var studio: Studio
    @Binding var importing: Bool

    var body: some View {
        GroupBox("Impression") {
            HStack(alignment: .top, spacing: 24) {
                Form {
                    Picker("Contenu", selection: $studio.source) {
                        ForEach(Studio.Source.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    switch studio.source {
                    case .test:
                        Text("Règle graduée : le dernier chiffre imprimé indique la largeur réelle de la tête.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    case .text:
                        TextField("Texte", text: $studio.text, axis: .vertical)
                            .lineLimit(3 ... 8)
                        Stepper("Taille : \(Int(studio.fontSize)) pt", value: $studio.fontSize, in: 10 ... 120, step: 2)
                    case .image:
                        HStack {
                            Button("Choisir une image…") { importing = true }
                            Text(studio.imageName ?? "ou glissez-la sur l'aperçu")
                                .foregroundStyle(.secondary)
                        }
                    }

                    Picker("Largeur de tête", selection: $studio.width) {
                        ForEach([96, 192, 384, 576], id: \.self) { Text("\($0) points").tag($0) }
                    }
                    Toggle("Tramage (dégradés, photos)", isOn: $studio.dithering)
                    Slider(value: $studio.brightness, in: -0.4 ... 0.4) { Text("Luminosité") }

                    Section("Réglages imprimante") {
                        Picker("Protocole", selection: $studio.family) {
                            ForEach(PrinterFamily.allCases) { Text($0.title).tag($0) }
                        }
                        Picker("Densité", selection: $studio.density) {
                            Text("Ne pas envoyer").tag(Int?.none)
                            Text("Légère").tag(Int?.some(0))
                            Text("Moyenne").tag(Int?.some(1))
                            Text("Foncée").tag(Int?.some(2))
                        }
                        Picker("Papier", selection: $studio.paper) {
                            Text("Ne pas envoyer").tag(PaperType?.none)
                            ForEach(PaperType.allCases) { Text($0.title).tag(PaperType?.some($0)) }
                        }
                        Toggle("Bandeau continu (sans blanc entre les impressions)", isOn: $studio.continuous)
                        Stepper("Avance après : \(studio.feedDots) points", value: $studio.feedDots, in: 0 ... 240, step: 8)
                            .disabled(studio.continuous)
                        Picker("Vitesse d'envoi", selection: $ble.speed) {
                            ForEach(TransferSpeed.allCases) { Text($0.title).tag($0) }
                        }
                        if let bitmap = studio.bitmap {
                            Text("Durée estimée : environ \(max(1, bitmap.data.count / ble.speed.bytesPerSecond)) s. Si l'impression coupe en route, choisissez une vitesse plus lente.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    HStack {
                        Button("Imprimer") {
                            if let bitmap = studio.bitmap { ble.printBitmap(bitmap, settings: studio.jobSettings) }
                        }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut("p")
                        .disabled(!ble.isReady || studio.bitmap == nil || ble.isSending)
                        if studio.continuous {
                            Button("Faire sortir le papier") { ble.feedPaper() }
                                .disabled(!ble.isReady || ble.isSending)
                                .help("À la fin du bandeau : avance le papier pour pouvoir le découper.")
                        }
                        if ble.isSending {
                            ProgressView(value: ble.progress ?? 1).frame(width: 140)
                            Button("Annuler") { ble.cancelSending() }
                        }
                    }
                    if !ble.isReady {
                        Text(ble.connectedID == nil
                             ? "Imprimante déconnectée : reconnectez-la dans la liste à gauche."
                             : "Connexion en cours…")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: 460)

                PreviewPane(studio: studio)
            }
            .padding(6)
        }
    }
}

struct PreviewPane: View {
    let studio: Studio

    var body: some View {
        VStack(spacing: 8) {
            ScrollView {
                if let image = studio.preview {
                    Image(decorative: image, scale: 1)
                        .interpolation(.none)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 280)
                        .background(Color.white)
                        .border(Color.secondary.opacity(0.4))
                } else {
                    ContentUnavailableView("Aucun aperçu", systemImage: "photo")
                        .frame(width: 280, height: 200)
                }
            }
            .frame(width: 300, height: 420)
            if let bitmap = studio.bitmap {
                Text("\(bitmap.width) × \(bitmap.height) points · \(bitmap.height / 8) mm")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first else { return false }
            studio.loadImage(from: url)
            return true
        }
    }
}

// MARK: - Journal

struct LogView: View {
    let ble: PrinterBLE

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Journal").font(.headline)
                Spacer()
                Button("Copier") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(ble.logText, forType: .string)
                }
                Button("Effacer") { ble.clearLog() }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            Divider()
            ScrollViewReader { proxy in
                List(ble.log) { line in
                    Text("\(line.date.formatted(date: .omitted, time: .standard))  \(line.symbol) \(line.text)")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(line.color)
                        .textSelection(.enabled)
                        .id(line.id)
                }
                .onChange(of: ble.log.count) {
                    if let last = ble.log.last { proxy.scrollTo(last.id, anchor: .bottom) }
                }
            }
        }
    }
}

private extension LogLine {
    var symbol: String {
        switch kind {
        case .info: "·"
        case .sent: "→"
        case .received: "←"
        case .error: "!"
        }
    }

    var color: Color {
        switch kind {
        case .info: .secondary
        case .sent: .blue
        case .received: .green
        case .error: .red
        }
    }
}
