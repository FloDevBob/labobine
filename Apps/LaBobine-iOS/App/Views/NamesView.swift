import BobineModel
import SwiftUI

/// Pseudos d'une soirée déjà ouverte : qui est pris, en ajouter pour les invités de dernière minute, retirer les libres.
struct NamesView: View {
    let party: Party

    @Environment(Backend.self) private var backend
    @Environment(\.dismiss) private var dismiss
    @State private var names: [NameRow] = []
    @State private var loading = true
    @State private var newName = ""
    @State private var error: String?
    @FocusState private var typing: Bool

    private var taken: [NameRow] { names.filter { $0.claimedBy != nil } }
    private var free: [NameRow] { names.filter { $0.claimedBy == nil } }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        TextField("Ajouter un pseudo", text: $newName)
                            .focused($typing)
                            .submitLabel(.done)
                            .onSubmit(addTyped)
                        Button("Ajouter", action: addTyped).disabled(trimmed.isEmpty)
                    }
                    Menu {
                        ForEach(NameCollection.allCases) { collection in
                            Button(collection.label) { add(collection.names(cheeky: false)) }
                            Button("\(collection.label), un brin transgressif") { add(collection.names(cheeky: true)) }
                        }
                    } label: {
                        Label("Ajouter une collection", systemImage: "sparkles")
                    }
                } footer: {
                    if let error {
                        Text(error).foregroundStyle(.red)
                    } else {
                        Text("Les invités peuvent aussi inventer le leur. Un pseudo ne sert qu'une fois par soirée.")
                    }
                }

                Section("Libres · \(free.count)") {
                    if free.isEmpty {
                        Text(loading ? "Chargement…" : "Plus aucun pseudo libre.").foregroundStyle(.secondary)
                    }
                    ForEach(free, id: \.name) { Text($0.name) }
                        .onDelete { remove($0.map { free[$0].name }) }
                }

                if !taken.isEmpty {
                    Section("Pris · \(taken.count)") {
                        ForEach(taken, id: \.name) { row in
                            Label(row.name, systemImage: "person.fill.checkmark").foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Pseudos")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fermer", systemImage: "checkmark") { dismiss() }
                }
            }
            .refreshable { await load() }
            .task { await load() }
        }
    }

    private var trimmed: String { newName.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func load() async {
        do {
            names = try await backend.names(party: party.id)
            error = nil
        } catch {
            self.error = "Liste impossible à charger. Vérifie ta connexion."
        }
        loading = false
    }

    private func addTyped() {
        let name = String(trimmed.prefix(40))
        guard !name.isEmpty else { return }
        if names.contains(where: { NameKey.of($0.name) == NameKey.of(name) }) {
            error = "« \(name) » existe déjà dans cette soirée."
            return
        }
        newName = ""
        typing = true
        add([name])
    }

    private func add(_ list: [String]) {
        Task {
            do {
                try await backend.addNames(list, party: party.id)
                await load()
            } catch {
                self.error = "Ajout impossible. Vérifie ta connexion et réessaie."
            }
        }
    }

    private func remove(_ list: [String]) {
        names.removeAll { $0.claimedBy == nil && list.contains($0.name) }
        Task {
            do {
                for name in list { try await backend.removeFreeName(name, party: party.id) }
                await load()
            } catch {
                await load()
                self.error = "Retrait impossible. Vérifie ta connexion et réessaie."
            }
        }
    }
}
