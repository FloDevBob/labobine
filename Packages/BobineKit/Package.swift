// swift-tools-version: 6.2
import PackageDescription

// BobineKit : code partagé entre l'app iPhone (La Bobine) et l'outil Mac (PocketPrint).
// - BobineModel   types partagés (image 1 bit, soirée, envoi, style)
// - BobinePrinter protocole Lujiang, Bluetooth, file d'envoi lente (MainActor)
// - BobineRender  rendu des envois en image 1 bit (fonctions pures, utilisables hors du fil principal)

let package = Package(
    name: "BobineKit",
    defaultLocalization: "fr",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "BobineModel", targets: ["BobineModel"]),
        .library(name: "BobinePrinter", targets: ["BobinePrinter"]),
        .library(name: "BobineRender", targets: ["BobineRender"]),
    ],
    targets: [
        .target(name: "BobineModel"),
        .target(
            name: "BobinePrinter",
            dependencies: ["BobineModel"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .target(
            name: "BobineRender",
            dependencies: ["BobineModel"],
            // Polices du site (paquets Fontsource) : mêmes fichiers, mêmes coupures de lignes.
            // Stickers : PNG tirés des SVG du site (scripts/stickers.sh).
            resources: [.copy("Resources/Fonts"), .copy("Resources/Stickers")]
        ),
        .testTarget(name: "BobineModelTests", dependencies: ["BobineModel"]),
        .testTarget(name: "BobinePrinterTests", dependencies: ["BobinePrinter"]),
        .testTarget(name: "BobineRenderTests", dependencies: ["BobineRender"]),
    ],
    swiftLanguageModes: [.v6]
)
