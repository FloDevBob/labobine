import BobinePrinter
import SwiftUI

@main
struct LaBobineApp: App {
    @State private var backend = Backend()
    @State private var printer: PrinterBLE = {
        let printer = PrinterBLE()
        printer.remembersPrinter = true // reconnexion automatique à la dernière imprimante
        printer.speed = .normal // jamais plus vite que « Normale » sans test (CLAUDE.md)
        return printer
    }()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(backend)
                .environment(printer)
                .tint(Palette.accent)
                .onOpenURL { url in
                    Task { try? await backend.handle(url) }
                }
        }
    }
}

struct RootView: View {
    @Environment(Backend.self) private var backend

    var body: some View {
        switch backend.auth {
        case .unknown:
            ProgressView()
        case .signedOut:
            SignInView()
        case .signedIn:
            PartiesView()
        }
    }
}
