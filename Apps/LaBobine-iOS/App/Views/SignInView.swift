import SwiftUI

/// Connexion de l'organisateur : un lien magique par e-mail, une seule fois sur cet iPhone.
struct SignInView: View {
    @Environment(Backend.self) private var backend
    @State private var email = ""
    @State private var sentTo: String?
    @State private var sending = false
    @State private var error: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                BobineLogo()
                VStack(alignment: .leading, spacing: 8) {
                    Text("La Bobine")
                        .font(.largeTitle.bold())
                    Text("Les invités envoient leurs mots et leurs photos, cet iPhone les imprime en un long ruban.")
                        .foregroundStyle(.secondary)
                }

                if let sentTo {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Regarde tes e-mails", systemImage: "envelope.open.fill")
                            .font(.headline)
                        Text("Un lien de connexion est parti à \(sentTo). Ouvre-le **sur cet iPhone** : il te ramène directement ici.")
                        Button("Renvoyer ou changer d'adresse") { self.sentTo = nil }
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Palette.mint.opacity(0.35), in: RoundedRectangle(cornerRadius: 16))
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Organisateur").font(.headline)
                        TextField("ton@adresse.fr", text: $email)
                            .textContentType(.emailAddress)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .padding(14)
                            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
                            .accessibilityLabel("Adresse e-mail")
                            .onSubmit(send)
                        Button(action: send) {
                            Label(sending ? "Envoi…" : "Recevoir le lien de connexion", systemImage: "paperplane.fill")
                                .frame(maxWidth: .infinity, minHeight: 32)
                        }
                        .buttonStyle(.glassProminent)
                        .disabled(sending || !email.contains("@"))
                        if let error {
                            Text(error).foregroundStyle(.red).font(.callout)
                        }
                        Text("Pas de mot de passe : tu reçois un lien par e-mail, une seule fois sur cet iPhone.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(24)
            .padding(.top, 40)
        }
    }

    private func send() {
        guard email.contains("@"), !sending else { return }
        sending = true
        error = nil
        Task {
            do {
                try await backend.sendMagicLink(to: email)
                sentTo = email
            } catch {
                self.error = "Le lien n'a pas pu partir. Vérifie l'adresse et ta connexion, puis réessaie dans une minute."
            }
            sending = false
        }
    }
}
