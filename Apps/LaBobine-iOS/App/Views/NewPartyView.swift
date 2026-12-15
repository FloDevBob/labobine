import BobineModel
import BobinePrinter
import SwiftUI

/// Nouvelle soirée (maquette App_Nouvelle) : nom, code, noms incroyables, messages prêts, réglages d'impression.
struct NewPartyView: View {
    var onCreated: (Party) -> Void

    @Environment(Backend.self) private var backend
    @Environment(\.dismiss) private var dismiss
    @State private var draft = PartyDraft(names: Array(NameSuggestions.all.prefix(12)), presets: NameSuggestions.presets)
    @State private var codeEdited = false
    @State private var newName = ""
    @State private var newPreset = ""
    @State private var importing: ListImport.Kind?
    @State private var saving = false
    @State private var error: String?
    @FocusState private var focus: Field?

    private enum Field { case name, code, newName, newPreset }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Nom de la soirée", text: $draft.name, prompt: Text("Noël chez Flo"))
                        .font(.title3.weight(.semibold))
                        .focused($focus, equals: .name)
                        .onChange(of: draft.name) { _, name in
                            if !codeEdited { draft.code = name.isEmpty ? "" : PartyCode.suggest(from: name) }
                        }
                    HStack {
                        Text("Code")
                        TextField("NOEL-26", text: Binding(
                            get: { draft.code },
                            set: { draft.code = PartyCode.normalize($0); codeEdited = true }
                        ))
                        .font(.body.monospaced().weight(.semibold))
                        .multilineTextAlignment(.trailing)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .focused($focus, equals: .code)
                        Button {
                            draft.code = PartyCode.suggest(from: draft.name.isEmpty ? "Fête" : draft.name)
                            codeEdited = true
                        } label: {
                            Image(systemName: "arrow.triangle.2.circlepath")
                        }
                        .accessibilityLabel("Générer un autre code")
                    }
                } footer: {
                    if !draft.code.isEmpty, !PartyCode.isValid(draft.code) {
                        Text("De 3 à 16 caractères : lettres, chiffres et tirets.").foregroundStyle(.red)
                    } else {
                        Text("Les invités le tapent s'ils n'ont pas scanné le QR code.")
                    }
                }

                Section {
                    FlowLayout(spacing: 8) {
                        ForEach(Array(draft.names.enumerated()), id: \.element) { index, name in
                            NameChip(label: name, index: index) {
                                draft.names.removeAll { $0 == name }
                            }
                        }
                    }
                    .padding(.vertical, 4)
                    HStack {
                        TextField("Ajouter un nom", text: $newName)
                            .focused($focus, equals: .newName)
                            .onSubmit(addName)
                            .submitLabel(.done)
                        Button("Ajouter", action: addName).disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    Button { importing = .names } label: {
                        Label("Coller une liste de noms", systemImage: "doc.on.clipboard")
                    }
                } header: {
                    HStack {
                        Text("Noms incroyables · \(draft.names.count)")
                        Spacer()
                        Menu("Suggestions") {
                            Button("Ajouter des suggestions") { addSuggestions() }
                            Button("Tout effacer", role: .destructive) { draft.names.removeAll() }
                        }
                        .font(.subheadline)
                        .textCase(nil)
                    }
                } footer: {
                    Text("Chaque invité en choisit un. Un nom pris n'est plus proposé aux autres.")
                }

                Section {
                    ForEach(draft.presets, id: \.self) { preset in
                        Text(preset)
                    }
                    .onDelete { draft.presets.remove(atOffsets: $0) }
                    .onMove { draft.presets.move(fromOffsets: $0, toOffset: $1) }
                    HStack {
                        TextField("Ajouter un message", text: $newPreset)
                            .focused($focus, equals: .newPreset)
                            .onSubmit(addPreset)
                            .submitLabel(.done)
                        Button("Ajouter", action: addPreset).disabled(newPreset.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    Button { importing = .messages } label: {
                        Label("Coller une liste de messages", systemImage: "doc.on.clipboard")
                    }
                } header: {
                    Text("Messages prêts")
                }

                Section("Impression") {
                    Toggle(isOn: $draft.settings.showTime) {
                        Text("Heure sur la bande")
                        Text("Sous chaque envoi, avec le nom")
                    }
                    Toggle(isOn: $draft.settings.requireValidation) {
                        Text("Valider avant impression")
                        Text(draft.settings.requireValidation ? "Tu valides chaque envoi" : "Désactivé : tout s'imprime direct")
                    }
                    Picker("Séparateur", selection: $draft.settings.separator) {
                        Text("Étoiles").tag(Separator.stars)
                        Text("Tirets").tag(Separator.dashes)
                        Text("Ciseaux").tag(Separator.scissors)
                        Text("Aucun").tag(Separator.none)
                    }
                    Stepper(value: $draft.settings.minDelaySeconds, in: 0 ... 120, step: 10) {
                        Text("Un envoi par invité toutes les")
                        Text(draft.settings.minDelaySeconds == 0 ? "sans limite" : "\(draft.settings.minDelaySeconds) s")
                    }
                }

                if let error {
                    Section { Text(error).foregroundStyle(.red) }
                }
            }
            .navigationTitle("Nouvelle soirée")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler", systemImage: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Créer", systemImage: "checkmark", action: create)
                        .disabled(!canCreate)
                }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 6) {
                    Button(action: create) {
                        Label(saving ? "Création…" : "Ouvrir la soirée", systemImage: "qrcode")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 36)
                    }
                    .buttonStyle(.glassProminent)
                    .disabled(!canCreate)
                    Text("Imprime le ticket QR code que les invités scannent.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
            }
            .sheet(item: $importing) { kind in
                ImportView(kind: kind, existing: kind == .names ? draft.names : draft.presets) { items, replace in
                    switch kind {
                    case .names: draft.names = replace ? items : draft.names + items
                    case .messages: draft.presets = replace ? items : draft.presets + items
                    }
                }
            }
            .onAppear { focus = .name }
        }
        .interactiveDismissDisabled(saving)
    }

    private var canCreate: Bool {
        !saving && !draft.name.trimmingCharacters(in: .whitespaces).isEmpty && PartyCode.isValid(draft.code) && !draft.names.isEmpty
    }

    private func addName() {
        let name = newName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        if !draft.names.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) {
            draft.names.append(String(name.prefix(40)))
        }
        newName = ""
        focus = .newName
    }

    private func addPreset() {
        let text = newPreset.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        draft.presets.append(String(text.prefix(120)))
        newPreset = ""
        focus = .newPreset
    }

    private func addSuggestions() {
        let known = Set(draft.names.map { $0.lowercased() })
        draft.names += NameSuggestions.all.filter { !known.contains($0.lowercased()) }.prefix(8)
    }

    private func create() {
        guard canCreate else { return }
        saving = true
        error = nil
        Task {
            do {
                let party = try await backend.create(draft)
                dismiss()
                onCreated(party)
            } catch {
                self.error = (error as? LocalizedError)?.errorDescription ?? "La soirée n'a pas pu être créée. Vérifie ta connexion et réessaie."
            }
            saving = false
        }
    }
}

extension ListImport.Kind: Identifiable {
    var id: Self { self }
}
