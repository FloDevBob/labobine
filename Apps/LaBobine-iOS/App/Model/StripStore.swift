import BobineModel
import BobineRender
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Les tickets imprimés d'une soirée, gardés sur l'iPhone dans l'ordre d'impression
/// (un PNG par ticket) : de quoi recomposer l'image de toute la bande à la fin, même après un redémarrage de l'app.
/// Rien n'est envoyé au serveur : l'image reste sur cet iPhone.
nonisolated struct StripStore: Sendable {
    let directory: URL

    init(party: UUID) {
        let base = URL.applicationSupportDirectory.appending(path: "Bandes", directoryHint: .isDirectory)
        directory = base.appending(path: party.uuidString, directoryHint: .isDirectory)
    }

    /// Fichiers des tickets, dans l'ordre.
    var files: [URL] {
        let urls = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return urls.filter { $0.pathExtension == "png" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// Ajoute un ticket imprimé à la suite.
    func append(_ ticket: Bitmap) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let index = (files.last.flatMap { Int($0.deletingPathExtension().lastPathComponent) } ?? 0) + 1
        let url = directory.appending(path: String(format: "%06d.png", index))
        guard let image = Raster.preview(ticket) else { return }
        try Self.writePNG(image, to: url)
    }

    /// Toute la bande, tickets bout à bout.
    func strip() -> Bitmap? {
        let tickets: [Bitmap] = files.compactMap { url in
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
            return Raster.bitmap(from: image, width: image.width, dithering: false)
        }
        return TicketRender.strip(tickets)
    }

    /// PNG de la bande dans un dossier temporaire, à partager ou enregistrer.
    func export(named name: String) throws -> URL? {
        guard let strip = strip(), let image = Raster.preview(strip) else { return nil }
        let safe = name.replacingOccurrences(of: "/", with: "-")
        let url = URL.temporaryDirectory.appending(path: "La Bobine - \(safe).png")
        try Self.writePNG(image, to: url)
        return url
    }

    static func writePNG(_ image: CGImage, to url: URL) throws {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    }
}
