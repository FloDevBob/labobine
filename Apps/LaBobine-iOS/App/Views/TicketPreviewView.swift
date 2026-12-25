import BobineModel
import BobinePrinter
import SwiftUI

/// Le ticket tel qu'il sortira, avant impression : l'imprimer tout de suite ou le retirer.
struct TicketPreviewView: View {
    let live: LiveParty
    let submission: Submission

    @Environment(PrinterBLE.self) private var printer
    @Environment(\.dismiss) private var dismiss
    @State private var image: CGImage?
    @State private var failed = false

    /// Encore en attente ? (il a pu partir pendant qu'on regardait l'aperçu)
    private var isWaiting: Bool {
        live.current?.id != submission.id && live.queue.contains { $0.id == submission.id }
    }
    private var isRequested: Bool { live.requested.contains(submission.id) }

    var body: some View {
        NavigationStack {
            ScrollView {
                Group {
                    if let image {
                        Image(decorative: image, scale: 1)
                            .resizable()
                            .interpolation(.high)
                            .scaledToFit()
                            .background(.white)
                            .accessibilityElement()
                            .accessibilityLabel("Ticket de \(submission.authorName) : \(submission.preview)")
                    } else if failed {
                        ContentUnavailableView("Aperçu impossible", systemImage: "wifi.exclamationmark",
                                               description: Text("La photo n'a pas pu être téléchargée."))
                    } else {
                        ProgressView().frame(maxWidth: .infinity, minHeight: 200)
                    }
                }
                .frame(maxWidth: 320)
                .frame(maxWidth: .infinity)
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(submission.authorName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer", systemImage: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .destructiveAction) {
                    Button("Retirer", systemImage: "trash", role: .destructive) {
                        dismiss()
                        Task { await live.remove(submission) }
                    }
                    .disabled(!isWaiting)
                }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 6) {
                    Button {
                        live.printNow(submission)
                        dismiss()
                    } label: {
                        Label("Imprimer maintenant", systemImage: "printer.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 36)
                    }
                    .buttonStyle(.glassProminent)
                    .disabled(!isWaiting || isRequested)
                    Text(status).font(.footnote).foregroundStyle(.secondary)
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
            }
        }
        .task {
            image = await live.previewTicket(submission)
            failed = image == nil
        }
    }

    private var status: String {
        if !isWaiting { return "Ce ticket est déjà parti à l'impression." }
        if !printer.isReady { return "Il sortira dès que l'imprimante sera connectée." }
        if isRequested { return "Il va sortir." }
        return "Il passe devant les autres, même en pause."
    }
}
