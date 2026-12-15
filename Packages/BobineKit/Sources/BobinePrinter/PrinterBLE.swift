import Foundation
import BobineModel
import Observation
@preconcurrency import CoreBluetooth

public struct LogLine: Identifiable, Sendable {
    public enum Kind: Sendable { case info, sent, received, error }
    public let id = UUID()
    public let date = Date()
    public let kind: Kind
    public let text: String
}

public struct FoundDevice: Identifiable {
    public let id: UUID
    public let name: String
    public var rssi: Int
    public let peripheral: CBPeripheral
    /// Déjà connectée au système (Réglages › Bluetooth ou une autre app) : trouvée sans recherche.
    public var alreadyConnected = false

    public var isLikelyPrinter: Bool {
        let upper = name.uppercased()
        return ["CRAFTS", "LUCK", "DP_", "FICHERO", "D11", "PRINT"].contains { upper.contains($0) }
    }
}

/// Recherche, connexion et envoi d'octets à l'imprimante en Bluetooth Low Energy.
@Observable
public final class PrinterBLE: NSObject {
    // MARK: État visible

    public private(set) var bluetoothOn = false
    public private(set) var isScanning = false
    public private(set) var devices: [FoundDevice] = []
    public private(set) var connectedID: UUID?
    public private(set) var connectedName: String?
    public private(set) var isReady = false
    public private(set) var channelDescription = ""
    public private(set) var lastResponse: String?
    public private(set) var progress: Double?
    /// Vrai tant que des paquets restent à envoyer.
    public private(set) var isSending = false
    public private(set) var log: [LogLine] = []

    // Infos lues sur l'imprimante.
    public private(set) var model: String?
    public private(set) var firmware: String?
    public private(set) var serial: String?
    public private(set) var batteryLevel: Int?
    public private(set) var status: PrinterStatus?
    public private(set) var shutdownMinutes: Int?

    public var showAll = false
    public var speed: TransferSpeed = .normal

    public var visibleDevices: [FoundDevice] { showAll ? devices : devices.filter(\.isLikelyPrinter) }

    public var statusText: String {
        if !bluetoothOn { return "Bluetooth indisponible" }
        if isReady { return isSending ? "Envoi en cours…" : "Imprimante prête" }
        if connectedID != nil { return "Connexion…" }
        return isScanning ? "Recherche…" : "Bluetooth actif"
    }

    // MARK: Interne

    private enum Packet {
        case data(Data)
        case pause(Duration)
    }

    /// Services connus des imprimantes LuckPrinter (tous équivalents), par ordre de préférence.
    private static let knownChannels: [(service: CBUUID, write: CBUUID, notify: CBUUID)] = [
        (CBUUID(string: "18F0"), CBUUID(string: "2AF1"), CBUUID(string: "2AF0")),
        (CBUUID(string: "FF00"), CBUUID(string: "FF02"), CBUUID(string: "FF01")),
    ]
    private static let ignoredServices: Set<CBUUID> = [
        CBUUID(string: "1800"), CBUUID(string: "1801"), CBUUID(string: "180A"), CBUUID(string: "180F"),
    ]

    @ObservationIgnored private var central: CBCentralManager?
    @ObservationIgnored private var peripheral: CBPeripheral?
    @ObservationIgnored private var writeCharacteristic: CBCharacteristic?
    @ObservationIgnored private var pendingServices = 0
    /// Questions envoyées dont on attend la réponse, dans l'ordre (la réponse ne dit pas à quoi elle répond).
    @ObservationIgnored private var pendingQueries: [(query: InfoQuery, quiet: Bool, date: Date)] = []
    @ObservationIgnored private var queue: [Packet] = []
    @ObservationIgnored private var queuedBytes = 0
    @ObservationIgnored private var sentBytes = 0
    @ObservationIgnored private var withoutResponse = true
    @ObservationIgnored private var awaitingAck = false
    @ObservationIgnored private var pumpScheduled = false
    @ObservationIgnored private var isPrinting = false
    /// Faux si la déconnexion vient de l'imprimante : on se reconnecte alors tout seul.
    @ObservationIgnored private var userDisconnected = false
    @ObservationIgnored private var keepAliveTask: Task<Void, Never>?
    /// Impression en attente de fin (`print(_:settings:)`).
    @ObservationIgnored private var scanRequested = false
    @ObservationIgnored private var printWaiter: CheckedContinuation<Bool, Never>?
    @ObservationIgnored private var printFallback: Task<Void, Never>?
    /// Garde la dernière imprimante pour s'y reconnecter tout seul (app iPhone).
    public var remembersPrinter = false
    private static let rememberedKey = "BobinePrinter.lastPrinter"

    override public init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    // MARK: Recherche et connexion

    public func startScan() {
        // Bluetooth pas encore prêt (démarrage, alerte d'autorisation) : la recherche partira dès qu'il le sera.
        scanRequested = true
        guard let central, central.state == .poweredOn else { return }
        devices.removeAll()
        addSystemConnectedPrinters()
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        isScanning = true
        add(.info, "Recherche des appareils Bluetooth…")
    }

    /// Une imprimante déjà connectée au système (Réglages › Bluetooth, autre app) ne se signale plus :
    /// la recherche ne la verrait pas. On l'ajoute à la liste à partir des services connus.
    private func addSystemConnectedPrinters() {
        guard let central else { return }
        let services = Self.knownChannels.map(\.service)
        for peripheral in central.retrieveConnectedPeripherals(withServices: services)
            where !devices.contains(where: { $0.id == peripheral.identifier }) {
            let name = peripheral.name ?? "Imprimante"
            devices.append(FoundDevice(id: peripheral.identifier, name: name, rssi: 0, peripheral: peripheral, alreadyConnected: true))
            add(.info, "Déjà connectée au système : \(name)")
        }
    }

    public func stopScan() {
        scanRequested = false
        central?.stopScan()
        isScanning = false
    }

    /// Identifiant de la dernière imprimante connectée (si `remembersPrinter`).
    public var rememberedPrinterID: UUID? {
        UserDefaults.standard.string(forKey: Self.rememberedKey).flatMap(UUID.init(uuidString:))
    }

    public func forgetPrinter() {
        UserDefaults.standard.removeObject(forKey: Self.rememberedKey)
    }

    /// Se reconnecte à l'imprimante mémorisée si le Bluetooth est prêt. Vrai si une connexion est lancée.
    @discardableResult
    public func reconnectRemembered() -> Bool {
        guard remembersPrinter, connectedID == nil, let central, central.state == .poweredOn,
              let id = rememberedPrinterID,
              let known = central.retrievePeripherals(withIdentifiers: [id]).first else { return false }
        userDisconnected = false
        peripheral = known
        connectedID = known.identifier
        connectedName = known.name ?? "Imprimante"
        add(.info, "Reconnexion à \(connectedName ?? "l'imprimante")…")
        central.connect(known)
        return true
    }

    public func connect(_ device: FoundDevice) {
        stopScan()
        userDisconnected = false
        if remembersPrinter { UserDefaults.standard.set(device.id.uuidString, forKey: Self.rememberedKey) }
        peripheral = device.peripheral
        connectedID = device.id
        connectedName = device.name
        add(.info, "Connexion à \(device.name)…")
        central?.connect(device.peripheral)
    }

    public func disconnect() {
        userDisconnected = true
        if let peripheral { central?.cancelPeripheralConnection(peripheral) }
        resetConnection()
        connectedName = nil
    }

    private func resetConnection() {
        finishPrint(false)
        keepAliveTask?.cancel()
        keepAliveTask = nil
        peripheral = nil
        connectedID = nil
        isReady = false
        writeCharacteristic = nil
        channelDescription = ""
        pendingQueries.removeAll()
        queue.removeAll()
        awaitingAck = false
        isPrinting = false
        finishSending()
    }

    // MARK: Questions et réglages

    /// `quiet` : question automatique, sans trace dans le journal.
    public func ask(_ query: InfoQuery, quiet: Bool = false) {
        if quiet, isSending { return }
        let sent = enqueue([.bytes(query.bytes), .pause(.milliseconds(150))],
                           summary: "\(query.title) → \(Hex.string(query.bytes))", quiet: quiet)
        if sent { pendingQueries.append((query, quiet, Date())) }
    }

    /// Lit modèle, firmware, batterie, état et veille.
    public func fetchInfo(quiet: Bool = false) {
        for query in [InfoQuery.model, .firmware, .battery, .status, .shutdown] { ask(query, quiet: quiet) }
    }

    public func setShutdown(minutes: Int) {
        _ = enqueue([.bytes(Command.setShutdown(minutes: minutes)), .pause(.milliseconds(150))],
                    summary: "Mise en veille après \(minutes) min", quiet: false)
        ask(.shutdown)
    }

    public func printBitmap(_ bitmap: Bitmap, settings: JobSettings) {
        pendingQueries.removeAll()
        let parts = PrintJob.parts(for: bitmap, settings: settings)
        let seconds = max(1, bitmap.data.count / speed.bytesPerSecond)
        isPrinting = enqueue(parts, summary: "Impression \(bitmap.width) × \(bitmap.height) points, "
            + "\(bitmap.data.count) octets, environ \(seconds) s (\(settings.family.title), \(speed.title.lowercased()))",
            quiet: false)
    }

    /// Imprime et attend la fin : vrai si l'imprimante a tout reçu (réponse « OK », ou envoi complet sans coupure).
    /// Faux si aucune imprimante n'est prête ou si la liaison coupe en route : l'envoi est alors à refaire.
    public func print(_ bitmap: Bitmap, settings: JobSettings) async -> Bool {
        guard printWaiter == nil else { return false } // une impression à la fois
        printBitmap(bitmap, settings: settings)
        guard isPrinting else { return false }
        return await withCheckedContinuation { continuation in
            printWaiter = continuation
        }
    }

    private func finishPrint(_ ok: Bool) {
        printFallback?.cancel()
        printFallback = nil
        guard let waiter = printWaiter else { return }
        printWaiter = nil
        waiter.resume(returning: ok)
    }

    /// Fait sortir le papier (fin d'un bandeau continu).
    public func feedPaper(dots: UInt8 = 80) {
        _ = enqueue([
            .bytes(Command.wake), .pause(.milliseconds(50)),
            .bytes(PrinterFamily.lujiang.enable), .pause(.milliseconds(50)),
            .bytes(Command.feed(dots: dots)), .pause(.milliseconds(300)),
            .bytes(PrinterFamily.lujiang.stop),
        ], summary: "Sortie du papier (\(dots) points)", quiet: false)
    }

    /// Vide la file d'envoi (impression bloquée).
    public func cancelSending() {
        finishPrint(false)
        queue.removeAll()
        awaitingAck = false
        isPrinting = false
        finishSending()
        add(.info, "Envoi annulé.")
    }

    // MARK: Envoi

    /// Découpe en paquets et met en file. Faux si aucune imprimante n'est prête.
    @discardableResult
    private func enqueue(_ parts: [JobPart], summary: String, quiet: Bool) -> Bool {
        guard let peripheral, writeCharacteristic != nil else {
            if !quiet { add(.error, "Pas d'imprimante prête.") }
            return false
        }
        let maxLength = peripheral.maximumWriteValueLength(for: withoutResponse ? .withoutResponse : .withResponse)
        let chunk = max(1, min(maxLength, speed.chunkSize))
        for part in parts {
            switch part {
            case .pause(let duration):
                queue.append(.pause(duration))
            case .bytes(let bytes):
                var index = 0
                while index < bytes.count {
                    let end = min(index + chunk, bytes.count)
                    queue.append(.data(Data(bytes[index ..< end])))
                    index = end
                }
                queuedBytes += bytes.count
            }
        }
        isSending = true
        if !quiet { add(.sent, summary) }
        pump()
        return true
    }

    private func pump() {
        guard !pumpScheduled else { return }
        guard let peripheral, let characteristic = writeCharacteristic else { return }
        while let next = queue.first {
            switch next {
            case .pause(let duration):
                queue.removeFirst()
                schedulePump(after: duration)
                return
            case .data(let data):
                if withoutResponse {
                    guard peripheral.canSendWriteWithoutResponse else { return } // reprise dans peripheralIsReady
                } else if awaitingAck {
                    return // reprise dans didWriteValueFor
                }
                queue.removeFirst()
                peripheral.writeValue(data, for: characteristic, type: withoutResponse ? .withoutResponse : .withResponse)
                if !withoutResponse { awaitingAck = true }
                sentBytes += data.count
                progress = queuedBytes > 0 ? Double(sentBytes) / Double(queuedBytes) : nil
                if !queue.isEmpty {
                    schedulePump(after: speed.delay)
                    return
                }
            }
        }
        finishSending()
    }

    private func schedulePump(after duration: Duration) {
        pumpScheduled = true
        Task { @MainActor in
            try? await Task.sleep(for: duration)
            self.pumpScheduled = false
            self.pump()
        }
    }

    private func finishSending() {
        queuedBytes = 0
        sentBytes = 0
        progress = nil
        isSending = false
        // Tout est parti : certaines imprimantes ne répondent pas « OK ». On laisse le temps à la tête
        // de finir, puis on considère l'impression faite si la liaison n'a pas coupé entre-temps.
        if printWaiter != nil, printFallback == nil {
            printFallback = Task { @MainActor in
                try? await Task.sleep(for: .seconds(4))
                guard !Task.isCancelled else { return }
                self.isPrinting = false
                self.finishPrint(true)
            }
        }
    }

    /// Une question discrète toutes les 30 s : affiche la batterie à jour et garde la liaison active.
    private func startKeepAlive() {
        keepAliveTask?.cancel()
        keepAliveTask = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                guard !Task.isCancelled else { return }
                if self.isReady, !self.isSending {
                    self.ask(.battery, quiet: true)
                    self.ask(.status, quiet: true)
                }
            }
        }
    }

    // MARK: Réponses

    private func handleReply(_ bytes: [UInt8]) {
        // Fin d'impression : « OK » ou 0xAA.
        if isPrinting, bytes.first == 0xAA || Hex.readable(bytes).hasPrefix("OK") {
            isPrinting = false
            if !isSending { finishPrint(true) }
            lastResponse = "Impression terminée"
            add(.received, "Impression terminée (\(Hex.string(bytes)))")
            return
        }
        // Une question restée sans réponse ne doit pas décaler toutes les suivantes.
        pendingQueries.removeAll { Date().timeIntervalSince($0.date) > 3 }
        let pending = pendingQueries.isEmpty ? nil : pendingQueries.removeFirst()
        let text: String
        switch pending?.query {
        case .model?:
            model = Hex.text(bytes)
            text = "Modèle : \(model ?? "?")"
        case .firmware?:
            firmware = Hex.text(bytes)
            text = "Firmware : \(firmware ?? "?")"
        case .serial?:
            serial = Hex.text(bytes)
            text = "N° de série : \(serial ?? "?")"
        case .battery?:
            if let level = bytes.last, level <= 100 {
                batteryLevel = Int(level)
                text = "Batterie : \(level) %"
            } else {
                text = "Batterie : réponse inattendue"
            }
        case .status?:
            if let raw = bytes.last {
                let parsed = PrinterStatus(raw: raw)
                status = parsed
                text = "État : \(parsed.summary)"
            } else {
                text = "État : réponse vide"
            }
        case .shutdown?:
            if bytes.count >= 2 {
                let minutes = Int(bytes[bytes.count - 2]) << 8 | Int(bytes[bytes.count - 1])
                shutdownMinutes = minutes
                text = "Mise en veille après \(minutes) min"
            } else {
                text = "Veille : réponse inattendue"
            }
        case .all?, nil:
            let readable = Hex.readable(bytes)
            text = readable.isEmpty ? "Réponse" : readable
        }
        if pending?.quiet == true { return }
        lastResponse = text
        add(.received, "\(text)  (\(Hex.string(bytes)))")
    }

    // MARK: Journal

    public func clearLog() { log.removeAll() }

    public var logText: String {
        log.map { "\($0.date.formatted(date: .omitted, time: .standard)) \($0.text)" }.joined(separator: "\n")
    }

    private func add(_ kind: LogLine.Kind, _ text: String) {
        log.append(LogLine(kind: kind, text: text))
        if log.count > 2000 { log.removeFirst(log.count - 2000) }
    }

    // MARK: Choix du canal

    private func chooseChannel(_ peripheral: CBPeripheral) {
        let services = peripheral.services ?? []
        var write: CBCharacteristic?
        var notify: CBCharacteristic?
        for channel in Self.knownChannels {
            guard let service = services.first(where: { $0.uuid == channel.service }) else { continue }
            let characteristics = service.characteristics ?? []
            if let found = characteristics.first(where: { $0.uuid == channel.write }) {
                write = found
                notify = characteristics.first(where: { $0.uuid == channel.notify })
                break
            }
        }
        if write == nil {
            for service in services where !Self.ignoredServices.contains(service.uuid) {
                let characteristics = service.characteristics ?? []
                if let found = characteristics.first(where: { $0.properties.contains(.writeWithoutResponse) || $0.properties.contains(.write) }) {
                    write = found
                    notify = characteristics.first(where: { $0.properties.contains(.notify) || $0.properties.contains(.indicate) })
                    break
                }
            }
        }
        guard let write else {
            add(.error, "Aucune caractéristique d'écriture trouvée sur cet appareil.")
            return
        }
        writeCharacteristic = write
        withoutResponse = write.properties.contains(.writeWithoutResponse)
        if let notify { peripheral.setNotifyValue(true, for: notify) }
        let size = peripheral.maximumWriteValueLength(for: withoutResponse ? .withoutResponse : .withResponse)
        channelDescription = "Service \(write.service?.uuid.uuidString ?? "?") · écriture \(write.uuid.uuidString)"
            + (withoutResponse ? " (sans accusé)" : " (avec accusé)")
            + " · réponses \(notify?.uuid.uuidString ?? "—") · paquets jusqu'à \(size) octets"
        isReady = true
        add(.info, "Canal choisi : \(channelDescription)")
        startKeepAlive()
        // Laisse aux notifications le temps de s'activer avant de poser les questions.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(600))
            self.fetchInfo(quiet: true)
        }
    }

    private static func describe(_ properties: CBCharacteristicProperties) -> String {
        var names: [String] = []
        if properties.contains(.read) { names.append("lecture") }
        if properties.contains(.write) { names.append("écriture") }
        if properties.contains(.writeWithoutResponse) { names.append("écriture sans accusé") }
        if properties.contains(.notify) { names.append("notification") }
        if properties.contains(.indicate) { names.append("indication") }
        return names.joined(separator: ", ")
    }
}

// MARK: - CBCentralManagerDelegate

extension PrinterBLE: @preconcurrency CBCentralManagerDelegate {
    public func centralManagerDidUpdateState(_ central: CBCentralManager) {
        bluetoothOn = central.state == .poweredOn
        switch central.state {
        case .poweredOn: add(.info, "Bluetooth actif.")
        case .unauthorized: add(.error, "Accès au Bluetooth refusé : Réglages Système › Confidentialité et sécurité › Bluetooth.")
        case .poweredOff: add(.error, "Bluetooth éteint.")
        default: break
        }
        if !bluetoothOn { isScanning = false }
        if bluetoothOn {
            if !reconnectRemembered(), scanRequested { startScan() }
        }
    }

    public func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let name = peripheral.name ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? ""
        guard !name.isEmpty else { return }
        if let index = devices.firstIndex(where: { $0.id == peripheral.identifier }) {
            devices[index].rssi = RSSI.intValue
        } else {
            let device = FoundDevice(id: peripheral.identifier, name: name, rssi: RSSI.intValue, peripheral: peripheral)
            devices.append(device)
            if device.isLikelyPrinter { add(.info, "Trouvé : \(name)") }
        }
    }

    public func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        add(.info, "Connecté. Recherche des services…")
        peripheral.delegate = self
        peripheral.discoverServices(nil)
    }

    public func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        add(.error, "Échec de connexion : \(error?.localizedDescription ?? "inconnu")")
        resetConnection()
    }

    public func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        if isSending { add(.error, "Envoi interrompu : la liaison a coupé avant la fin. Essayez une vitesse plus lente.") }
        add(error == nil ? .info : .error, "Déconnecté\(error.map { " : \($0.localizedDescription)" } ?? ".")")
        resetConnection()
        guard !userDisconnected else { return }
        // L'imprimante a coupé (veille, saturation) : on se reconnecte dès qu'elle est disponible.
        self.peripheral = peripheral
        connectedID = peripheral.identifier
        add(.info, "Reconnexion automatique…")
        central.connect(peripheral)
    }
}

// MARK: - CBPeripheralDelegate

extension PrinterBLE: @preconcurrency CBPeripheralDelegate {
    public func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        if let error {
            add(.error, "Services : \(error.localizedDescription)")
            return
        }
        let services = peripheral.services ?? []
        add(.info, "Services : " + services.map(\.uuid.uuidString).joined(separator: ", "))
        pendingServices = services.count
        for service in services { peripheral.discoverCharacteristics(nil, for: service) }
    }

    public func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        for characteristic in service.characteristics ?? [] {
            add(.info, "  \(service.uuid.uuidString) › \(characteristic.uuid.uuidString) [\(Self.describe(characteristic.properties))]")
        }
        pendingServices -= 1
        if pendingServices <= 0 { chooseChannel(peripheral) }
    }

    public func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let data = characteristic.value else { return }
        handleReply([UInt8](data))
    }

    public func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        if let error {
            add(.error, "Notifications \(characteristic.uuid.uuidString) : \(error.localizedDescription)")
        }
    }

    public func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        awaitingAck = false
        if let error { add(.error, "Écriture : \(error.localizedDescription)") }
        pump()
    }

    public func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
        pump()
    }
}
