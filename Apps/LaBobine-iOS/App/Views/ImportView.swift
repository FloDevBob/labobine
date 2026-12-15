import SwiftUI
import UIKit

/// Coller une liste (maquette App_Import) : CSV, colonne de tableur, virgules ou une ligne par élément.
struct ImportView: View {
    @State var kind: ListImport.Kind
    let existing: [String]
    var onImport: (_ items: [String], _ replace: Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var raw = ""
    @State private var replace = false

    private var result: ListImport.Result {
        ListImport.parse(raw, kind: kind, existing: replace ? [] : existing)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Liste à compléter", selection: $kind) {
                        Text("Noms").tag(ListImport.Kind.names)
                        Text("Messages").tag(ListImport.Kind.messages)
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                }

                Section {
                    TextEditor(text: $raw)
                        .frame(minHeight: 120)
                        .font(.body)
                        .accessibilityLabel("Liste à coller")
                    Button {
                        if let text = UIPasteboard.general.string { raw = text }
                    } label: {
                        Label("Coller", systemImage: "doc.on.clipboard")
                    }
                } header: {
                    Text("Colle ici un CSV, une colonne de tableur ou une liste séparée par des virgules")
                        .textCase(nil)
                } footer: {
                    if !raw.isEmpty {
                        Label(result.detected, systemImage: "wand.and.stars")
                    }
                }

                if !result.items.isEmpty {
                    Section {
                        FlowLayout(spacing: 8) {
                            ForEach(Array(result.items.enumerated()), id: \.element.id) { index, item in
                                if item.duplicate {
                                    Text(item.label + " · déjà là")
                                        .strikethrough()
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 12)
                                        .frame(minHeight: 32)
                                        .overlay(Capsule().strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4])).foregroundStyle(.secondary))
                                } else {
                                    NameChip(label: item.label, index: index)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    } header: {
                        HStack {
                            Text("Aperçu · \(result.newItems.count) nouveaux")
                            Spacer()
                            if result.duplicates > 0 { Text("\(result.duplicates) déjà là") }
                        }
                    }
                }

                Section {
                    Toggle(isOn: $replace) {
                        Text("Remplacer la liste actuelle")
                        Text("Sinon, les éléments s'ajoutent à la suite")
                    }
                }
            }
            .navigationTitle("Coller une liste")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler", systemImage: "xmark") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    onImport(result.newItems, replace)
                    dismiss()
                } label: {
                    Text(ctaLabel)
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.glassProminent)
                .disabled(result.newItems.isEmpty)
                .padding()
            }
        }
    }

    private var ctaLabel: String {
        let count = result.newItems.count
        switch kind {
        case .names: return count <= 1 ? "Ajouter \(count) nom" : "Ajouter \(count) noms"
        case .messages: return count <= 1 ? "Ajouter \(count) message" : "Ajouter \(count) messages"
        }
    }
}
