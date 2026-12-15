import BobineModel
import BobineRender
import ImageIO
import Photos
import SwiftUI

/// Fin de soirée (maquette App_Fin) : toute la bande à relire, à enregistrer ou partager,
/// puis « Terminer et effacer la soirée en ligne ».
struct StripView: View {
    let live: LiveParty

    @State private var tickets: [StripTicket] = []
    @State private var isLoading = true
    @State private var stats: Stats?
    @State private var exportURL: URL?
    @State private var confirmEnd = false
    @State private var working = false
    @State private var notice: String?
    @State private var ended = false

    struct Stats {
        var submissions: Int
        var guests: Int
        var dots: Int
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 20)

            stripCard

            VStack(spacing: 10) {
                Button {
                    Task { await saveToPhotos() }
                } label: {
                    Label("Enregistrer l'image de la bande", systemImage: "square.and.arrow.down")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.glassProminent)
                .tint(Palette.mint)
                .foregroundStyle(Palette.ink)
                .disabled(exportURL == nil || working)

                if ended {
                    Label("Soirée terminée : tout est effacé en ligne.", systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Palette.accent)
                        .frame(maxWidth: .infinity, minHeight: 44)
                } else {
                    Button(role: .destructive) {
                        confirmEnd = true
                    } label: {
                        Text("Terminer et effacer la soirée en ligne")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 40)
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .tint(.red)
                    .disabled(working)
                }

                Text("Les messages et photos sont supprimés du serveur. L'image de la bande reste sur cet iPhone.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 20)
        }
        .padding(.bottom, 12)
        .background(Color(.systemGroupedBackground))
        .navigationTitle("La bande")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            if let exportURL {
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: exportURL) { Label("Partager", systemImage: "square.and.arrow.up") }
                }
            }
        }
        .overlay(alignment: .bottom) {
            if let notice {
                Text(notice)
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .glassEffect()
                    .padding(.bottom, 12)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .confirmationDialog("Effacer la soirée en ligne ?", isPresented: $confirmEnd, titleVisibility: .visible) {
            Button("Terminer et effacer", role: .destructive) { Task { await end() } }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Les envois et toutes les photos de « \(live.party.name) » seront supprimés du serveur, définitivement. Les invités ne pourront plus envoyer. L'image de la bande reste sur cet iPhone.")
        }
        .task { await load() }
    }

    private var subtitle: String {
        guard let stats else { return live.party.name }
        let meters = Double(stats.dots) / Double(PrintHead.dpi) * 0.0254
        let paper = meters.formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "fr_FR")))
        return "\(live.party.name) · \(stats.submissions) envois · \(stats.guests) invités · \(paper) m de papier"
    }

    /// La bande sur fond quadrillé, à faire défiler.
    private var stripCard: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(tickets) { ticket in
                    Image(decorative: ticket.image, scale: 1)
                        .interpolation(.none)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                }
            }
            .frame(width: 236)
            .background(.white)
            .shadow(color: .black.opacity(0.18), radius: 8, y: 4)
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity)
        }
        .overlay {
            if isLoading {
                ProgressView()
            } else if tickets.isEmpty {
                ContentUnavailableView("Rien d'imprimé pour l'instant", systemImage: "scroll",
                                       description: Text("Les tickets apparaissent ici une fois sortis de l'imprimante."))
            }
        }
        .background(GridPaper())
        .clipShape(RoundedRectangle(cornerRadius: 26))
        .padding(.horizontal, 16)
        .accessibilityLabel("Image de la bande")
    }

    // MARK: Actions

    private func load() async {
        let store = live.strip
        let name = live.party.name
        let loaded = await Self.loadTickets(store)
        tickets = loaded
        stats = Stats(submissions: live.printed.count, guests: live.guestCount, dots: loaded.reduce(0) { $0 + $1.image.height })
        isLoading = false
        exportURL = loaded.isEmpty ? nil : await Self.export(store, name: name)
    }

    @concurrent
    private static func loadTickets(_ store: StripStore) async -> [StripTicket] {
        store.files.compactMap { url in
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
            return StripTicket(id: url.lastPathComponent, image: image)
        }
    }

    @concurrent
    private static func export(_ store: StripStore, name: String) async -> URL? {
        try? store.export(named: name)
    }

    private func saveToPhotos() async {
        guard let exportURL else { return }
        working = true
        defer { working = false }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            await show("Autorise La Bobine à ajouter des photos dans Réglages.")
            return
        }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetCreationRequest.forAsset().addResource(with: .photo, fileURL: exportURL, options: nil)
            }
            await show("Image de la bande enregistrée dans Photos.")
        } catch {
            await show("L'image n'a pas pu être enregistrée.")
        }
    }

    private func end() async {
        working = true
        defer { working = false }
        do {
            try await live.end()
            withAnimation { ended = true }
        } catch {
            await show("L'effacement n'a pas abouti. Vérifie le réseau et réessaie.")
        }
    }

    private func show(_ text: String) async {
        withAnimation { notice = text }
        try? await Task.sleep(for: .seconds(3))
        withAnimation { notice = nil }
    }
}

struct StripTicket: Identifiable, Sendable {
    let id: String
    let image: CGImage
}

/// Fond à petits carreaux gris-bleu (celui du site).
private struct GridPaper: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 0xE7 / 255, green: 0xEB / 255, blue: 0xF1 / 255)))
            var lines = Path()
            for x in stride(from: 0, through: size.width, by: 18) {
                lines.move(to: CGPoint(x: x, y: 0))
                lines.addLine(to: CGPoint(x: x, y: size.height))
            }
            for y in stride(from: 0, through: size.height, by: 18) {
                lines.move(to: CGPoint(x: 0, y: y))
                lines.addLine(to: CGPoint(x: size.width, y: y))
            }
            context.stroke(lines, with: .color(Color(red: 0xCD / 255, green: 0xD4 / 255, blue: 0xDF / 255)), lineWidth: 1)
        }
    }
}
