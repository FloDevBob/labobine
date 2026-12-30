import AppKit
import BobineModel
import BobinePrinter
import BobineRender
import Observation

/// Ce qu'on veut imprimer et comment : produit l'image 1 bit et son aperçu.
@Observable
final class Studio {
    enum Source: String, CaseIterable, Identifiable {
        case test, text, image
        var id: Self { self }
        var title: String {
            switch self {
            case .test: "Page de test"
            case .text: "Texte"
            case .image: "Image"
            }
        }
    }

    var source: Source = .test { didSet { rebuild() } }
    var text = "Bonjour !" { didSet { rebuild() } }
    var fontSize: Double = 32 { didSet { rebuild() } }
    /// Largeur de la tête en points (384 pour la plupart des imprimantes de poche 57 mm).
    var width = 384 { didSet { rebuild() } }
    var dithering = true { didSet { rebuild() } }
    var brightness = 0.0 { didSet { rebuild() } }

    /// Bandeau continu : pas de blanc avant ni après, chaque impression prolonge la précédente.
    var continuous = false { didSet { rebuild() } }

    var family: PrinterFamily = .lujiang
    /// 2 : réglage de l'app officielle.
    var density: Int? = 2
    var paper: PaperType?
    var feedDots = 80

    private(set) var imageName: String?
    private(set) var bitmap: Bitmap?
    private(set) var preview: CGImage?
    @ObservationIgnored private var sourceImage: CGImage?

    init() { rebuild() }

    var jobSettings: JobSettings {
        JobSettings(family: family, density: density.map { UInt8($0) }, paper: paper,
                    feedDots: continuous ? 0 : UInt8(feedDots), continuous: continuous)
    }

    func loadImage(from url: URL) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let image = NSImage(contentsOf: url),
              let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }
        sourceImage = cgImage
        imageName = url.lastPathComponent
        if source == .image { rebuild() } else { source = .image }
    }

    func rebuild() {
        let image: CGImage? = switch source {
        case .test: Raster.testPage(width: width, greeting: "Bonjour Florian !")
        case .text: Raster.textImage(text, width: width, fontSize: fontSize, verticalMargin: continuous ? 0 : 8)
        case .image: sourceImage
        }
        guard let image else {
            bitmap = nil
            preview = nil
            return
        }
        let gray = Raster.grayscale(image, width: width)
        let result = Raster.monochrome(gray.pixels, width: width, height: gray.height, brightness: brightness, dithering: dithering)
        bitmap = result
        preview = Raster.preview(result)
    }
}
