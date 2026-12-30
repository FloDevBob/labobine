import BobineModel
@testable import BobinePrinter
import Testing

// Octets attendus : docs/PROTOCOLE.md (imprimante Crafts&Co, famille Lujiang).

@Suite("Protocole Lujiang")
struct ProtocolTests {
    @Test func commandesDeBase() {
        #expect(Command.density(2) == [0x10, 0xFF, 0x10, 0x00, 0x02])
        #expect(Command.wake == [UInt8](repeating: 0, count: 12))
        #expect(Command.feed(dots: 80) == [0x1B, 0x4A, 0x50])
        #expect(Command.markLast == [0x1B, 0xBB, 0xBB])
        #expect(Command.setShutdown(minutes: 300) == [0x10, 0xFF, 0x12, 0x01, 0x2C])
    }

    @Test func activationEtArret() {
        #expect(PrinterFamily.lujiang.enable == [0x10, 0xFF, 0xF1, 0x03])
        #expect(PrinterFamily.lujiang.stop == [0x10, 0xFF, 0xF1, 0x45])
        #expect(PrinterFamily.aiyin.enable == [0x10, 0xFF, 0xFE, 0x01])
        #expect(PrinterFamily.aiyin.stop == [0x10, 0xFF, 0xFE, 0x45])
    }

    @Test func questions() {
        #expect(InfoQuery.model.bytes == [0x10, 0xFF, 0x20, 0xF0])
        #expect(InfoQuery.firmware.bytes == [0x10, 0xFF, 0x20, 0xF1])
        #expect(InfoQuery.serial.bytes == [0x10, 0xFF, 0x20, 0xF2])
        #expect(InfoQuery.battery.bytes == [0x10, 0xFF, 0x50, 0xF1])
        #expect(InfoQuery.status.bytes == [0x10, 0xFF, 0x40])
        #expect(InfoQuery.shutdown.bytes == [0x10, 0xFF, 0x13])
    }

    @Test func enTeteImagePetitBoutiste() {
        #expect(Command.rasterHeader(widthBytes: 48, height: 300) == [0x1D, 0x76, 0x30, 0x00, 0x30, 0x00, 0x2C, 0x01])
    }

    @Test func etatDeLImprimante() {
        let status = PrinterStatus(raw: 0x24)
        #expect(status.noPaper && status.charging)
        #expect(!status.printing && !status.coverOpen && !status.overheated)
        #expect(PrinterStatus(raw: 0x40).overheated)
        #expect(PrinterStatus(raw: 0).summary == "prête")
    }

    /// Une page isolée : réveil, activation, image, marque de fin, avance, arrêt.
    @Test func pageIsolee() {
        let bitmap = Bitmap(width: 384, height: 2, data: [UInt8](repeating: 0xFF, count: 96))
        let settings = JobSettings(family: .lujiang, density: 1, feedDots: 80)
        let parts = PrintJob.parts(for: bitmap, settings: settings)
        let expected: [UInt8] = Command.density(1) + Command.wake + [0x10, 0xFF, 0xF1, 0x03]
            + [0x1D, 0x76, 0x30, 0x00, 48, 0, 2, 0] + [UInt8](repeating: 0xFF, count: 96)
            + [0x1B, 0xBB, 0xBB] + [0x1B, 0x4A, 80] + [0x10, 0xFF, 0xF1, 0x45]
        #expect(PrintJob.bytes(of: parts) == expected)
        #expect(parts.first == .bytes(Command.density(1)))
        #expect(parts.contains(.pause(.milliseconds(500))))
    }

    /// Bandeau continu : ni marque de fin ni avance, même si une avance est demandée.
    @Test func bandeauContinu() {
        let bitmap = Bitmap(blankWidth: 384, height: 3)
        var settings = JobSettings.ribbon
        settings.feedDots = 80
        let bytes = PrintJob.bytes(of: PrintJob.parts(for: bitmap, settings: settings))
        let expected: [UInt8] = Command.density(2) + Command.wake + [0x10, 0xFF, 0xF1, 0x03]
            + [0x1D, 0x76, 0x30, 0x00, 48, 0, 3, 0] + [UInt8](repeating: 0, count: 144)
            + [0x10, 0xFF, 0xF1, 0x45]
        #expect(bytes == expected)
    }

    /// Au-delà de 65 535 lignes, l'image est coupée en plusieurs blocs « GS v 0 ».
    @Test func tresLongueImage() {
        let bitmap = Bitmap(blankWidth: 8, height: 70_000)
        let parts = PrintJob.parts(for: bitmap, settings: JobSettings(continuous: true))
        let bytes = PrintJob.bytes(of: parts)
        let header1: [UInt8] = [0x1D, 0x76, 0x30, 0x00, 1, 0, 0xFF, 0xFF]
        let header2: [UInt8] = [0x1D, 0x76, 0x30, 0x00, 1, 0, 0x71, 0x11] // 4 465 lignes
        let start = 12 + 4
        #expect(Array(bytes[start ..< start + 8]) == header1)
        let second = start + 8 + 65_535
        #expect(Array(bytes[second ..< second + 8]) == header2)
    }

    @Test func vitesses() {
        #expect(TransferSpeed.normal.chunkSize == 60)
        #expect(TransferSpeed.normal.delay == .milliseconds(30))
        #expect(TransferSpeed.safe.chunkSize == 20)
        #expect(TransferSpeed.safe.delay == .milliseconds(50))
    }

    /// Canal FF03 : l'imprimante accorde des paquets et fixe leur taille.
    @Test func creditsDEcriture() {
        var credits = WriteCredits()
        credits.packetSent()
        #expect(!credits.isActive && credits.balance == 0)
        credits.receive([0x01, 0x04, 0x02, 0x64])
        #expect(credits.isActive && credits.balance == 4 && credits.payloadLimit == 100)
        credits.packetSent()
        #expect(credits.balance == 3)
        credits.receive([0x02, 0xF4, 0x01])
        #expect(credits.payloadLimit == 500)
        credits.receive([0x02, 0x00])
        #expect(credits.payloadLimit == 500)
    }

    /// Échange relevé le 30 décembre 2026 : un « OK » pour la densité, un autre après l'image, avant l'arrêt.
    @Test func confirmationDeFin() {
        let parts = PrintJob.parts(for: Bitmap(blankWidth: 384, height: 855), settings: .ribbon)
        let total = PrintJob.bytes(of: parts).count
        #expect(total == 41_073)
        let end = PrintJob.imageEnd(in: parts)
        #expect(end == total - 4) // il ne reste que la commande d'arrêt
        var confirmation = PrintConfirmation(imageEnd: end)
        confirmation.sent(total: 5)
        #expect(!confirmation.imageSent) // « OK » de la densité : ignoré
        confirmation.sent(total: end - 1)
        #expect(!confirmation.imageSent)
        confirmation.sent(total: end)
        #expect(confirmation.imageSent)
        #expect(PrintConfirmation.isOK([0x4F, 0x4B]) && PrintConfirmation.isOK([0xAA]))
        #expect(!PrintConfirmation.isOK([0x00]) && !PrintConfirmation.isOK([0x00, 0x64]))
    }

    @Test func incidents() {
        #expect(PrinterFault([0xFF, 0x01]) == .noPaper)
        #expect(PrinterFault([0xFF, 0x02]) == .coverOpen)
        #expect(PrinterFault([0xFF, 0x13]) == .overheated)
        #expect(PrinterFault([0xFF, 0x04]) == nil)
        #expect(PrinterFault([0x00, 0x64]) == nil && PrinterFault([0xFF, 0x10, 0, 0, 0, 0]) == nil)
    }

    @Test func reponses() {
        #expect(Hex.string([0x10, 0xFF, 0x0A]) == "10 FF 0A")
        #expect(Hex.text([0x00, 0x44, 0x50, 0x5F, 0x31, 0x00]) == "DP_1")
        #expect(Hex.readable([0x4F, 0x4B]) == "OK")
        #expect(Hex.readable([0xAA]) == "")
    }
}
