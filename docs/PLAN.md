# La Bobine : plan d'implémentation

> Les invités d'une soirée envoient des mots et des photos depuis leur téléphone. L'iPhone de l'organisateur, relié en Bluetooth à une imprimante thermique de poche, imprime tout à la suite en un long ruban. À la fin, on déroule la bobine.

Maquettes de référence : canevas Claude Design « La Bobine — maquettes » (site invités, app iPhone, palette, trame de points).
Contexte matériel : imprimante Crafts&Co (famille Lujiang / Luck Jingle), voir [PROTOCOLE.md](PROTOCOLE.md). Choix visuels : [DESIGN.md](DESIGN.md).

---

## 1. Architecture

```
 Téléphones des invités (4G/5G)            iPhone organisateur (4G/5G + Bluetooth)
 ┌──────────────────────────┐              ┌──────────────────────────────────┐
 │ Site web statique         │   Supabase   │ App « La Bobine »                │
 │ (GitHub Pages)            │ ───────────▶ │  temps réel → file → rendu       │
 │ nom · texte · photo       │  base +      │  → trame 1 bit → BLE → imprimante │
 └──────────────────────────┘  stockage +  └──────────────────────────────────┘
                                temps réel
```

- **Pas de Wi-Fi commun** : tout passe par Internet. Supabase sert de point de rendez-vous.
- **Le rendu se fait sur l'iPhone**, pas sur le site : une seule source de vérité pour la mise en page imprimée (polices, marques, trame), et le site reste léger.
- **Le site prépare quand même les photos** : redimensionnées à 768 px de large, en niveaux de gris, en JPEG ~80 %, avant envoi (rapide même en 4G faible).

### Dépôt (monorepo)

```
la-bobine/
├── CLAUDE.md                  conventions pour les sessions Claude
├── docs/                      PLAN, DESIGN, PROTOCOLE
├── Packages/BobineKit/        Swift package partagé iOS + macOS
│   ├── BobinePrinter          protocole Lujiang, BLE, file d'envoi lente
│   ├── BobineRender           rendu des envois → image 1 bit (texte, photo, trame)
│   └── BobineModel            types partagés (Soirée, Envoi, Style…)
├── Apps/
│   ├── LaBobine-iOS/          app organisateur (XcodeGen, SwiftUI)
│   └── PocketPrint-macOS/     outil Mac de diagnostic (repris de ~/Documents/PocketPrint)
├── web/                       site invités (Vite + TypeScript, sans framework)
└── supabase/                  migrations SQL, politiques RLS, fonctions RPC
```

## 2. Données (Supabase)

### Tables

| Table | Colonnes principales |
|---|---|
| `parties` | `id`, `code` (unique, ex. `NOEL-26`), `name`, `owner` (auth uid), `status` (`open` / `paused` / `closed`), `settings` jsonb (`min_delay_s`, `show_time`, `separator`, `require_validation`), `created_at` |
| `party_names` | `party_id`, `name`, `claimed_by` (auth uid, nullable), `claimed_at` |
| `party_presets` | `party_id`, `text`, `position` |
| `submissions` | `id`, `party_id`, `author` (uid), `author_name`, `kind` (`text` / `photo`), `text`, `style` jsonb (`font` hand/sans/serif, `size` M/L/XL, `marks` {index: circle/under}), `photo_path`, `layout` (polaroid/full/comic/points), `caption`, `status` (`queued` / `printing` / `printed` / `removed`), `created_at`, `printed_at` |

### Identité des invités, sans compte
- Le site ouvre une **session anonyme Supabase** (`signInAnonymously`) gardée dans le navigateur. C'est le « cookie » : le même téléphone garde son nom toute la soirée.
- L'organisateur se connecte une fois sur l'iPhone (lien magique par e-mail) : ses soirées lui appartiennent.

### Sécurité (RLS + fonctions)
Les invités ne lisent ni n'écrivent les tables directement. Ils passent par quatre fonctions RPC `security definer` :
- `join_party(code)` → nom de la soirée, noms encore libres, messages prêts, réglages utiles.
- `claim_name(code, name)` → réserve un nom de façon atomique (refus s'il est déjà pris ; un invité = un nom).
- `claim_custom_name(code, name)` → pseudo inventé par l'invité, refusé s'il existe déjà dans la soirée (accents et majuscules ignorés).
- `submit(code, payload)` → vérifie que la soirée est ouverte, que l'invité a un nom, le délai minimum entre deux envois, la taille du texte ; insère l'envoi.

Photos : bucket privé `photos`, chemin `party_id/uid/uuid.jpg`, envoi autorisé seulement dans son propre dossier, taille max 1,5 Mo. L'organisateur lit tout ce qui concerne ses soirées (politique sur `owner`).

Temps réel : l'app s'abonne aux insertions de `submissions` filtrées sur `party_id`.

Nettoyage : « Terminer et effacer » supprime envois, photos et noms côté serveur.

> Attention : un projet Supabase gratuit se met en pause après une semaine sans activité. Le réveiller (ou l'ouvrir dans l'app) la veille de la soirée.

## 3. Site invités (`web/`)

Écrans (cf. maquettes) : **Choisir son pseudo** (dans la liste ou « Autre… ») → **Écrire** / **Photo** → **Ça déroule !**
- URL : `…/?e=NOEL-26` (le QR code imprimé y mène). Sans code : champ pour le saisir.
- Écrire : police Manuscrit / Sans / Serif, taille M / L / XL, toucher un mot pour l'entourer puis le souligner, messages prêts.
- Photo : prendre ou importer (`<input type="file" accept="image/*" capture>`), légende optionnelle, mise en page Polaroid / Pleine / BD / Points. L'aperçu est une approximation CSS ; le vrai rendu est fait par l'iPhone.
- Animation d'envoi jouée une fois, compteur avant le prochain envoi.
- Pas d'historique. Hors ligne : message clair, réessai.
- Déploiement : GitHub Pages via GitHub Actions (le dépôt, ou un dépôt dédié au site, doit être public pour Pages sur un compte gratuit).

## 4. App iPhone organisateur (`Apps/LaBobine-iOS`)

- **Soirées** : liste, « Nouvelle soirée » (nom, code, collection de pseudos, messages prêts, import par collage CSV / virgules / lignes, heure sur la bande, séparateur, validation avant impression désactivée par défaut, délai entre deux envois : 30 s par défaut).
- **Ouvrir la soirée** → imprime le ticket QR (CoreImage `CIQRCodeGenerator`).
- **En direct** : état imprimante + batterie, pause (les envois s'accumulent), file d'attente (aperçu, imprimer maintenant, retirer), pseudos de la soirée (ajouter, retirer), déjà imprimés, réimprimer le QR, sortir le papier, message de l'hôte.
- **Impression** : un envoi à la fois, bandeau continu (pas d'avance entre deux envois), nom + heure + séparateur sous chaque envoi.
- **Fin** : image de toute la bande (assemblage des rendus) à enregistrer ou partager, « Terminer et effacer la soirée en ligne ».
- **iOS** : l'app reste au premier plan, `isIdleTimerDisabled = true`, iPhone branché. Reconnexion Bluetooth automatique.
- Signature sans compte payant : installation depuis Xcode, valable 7 jours (réinstaller la veille).

## 5. Rendu imprimé (`BobineRender`)

Largeur 384 points (48 mm, 203 dpi), sortie 1 bit (1 = noir).
- **Texte** : polices embarquées (Caveat, Bricolage Grotesque, DM Serif Display, Permanent Marker, Special Elite, Bangers — toutes OFL), trois tailles, marques dessinées à la main (ellipse irrégulière, soulignement ondulé).
- **Photo** : Polaroid (cadre, scotch noir, flèche qui chevauche la photo, légende au marqueur), Pleine (coins arrondis), BD (cadre épais, encart « Pendant ce temps… », légende Bangers), Points (trame).
- **Trame « Points »** : points ronds sur une grille inclinée à 45°, espacement **6 points**, rayon = `6 × 0,71 × √(sombre)`, image éclaircie avant (gamma 0,7). C'est la première version validée sur le canevas.
- **Autres photos** : niveaux de gris + tramage Floyd–Steinberg.
- **Pied** : `— Nom` + heure en Courier Prime 700, puis séparateur.
- Tests : rendus de référence (snapshots PNG) pour chaque style.

## 6. Jalons

| # | Jalon | Contenu | Fini quand… |
|---|---|---|---|
| M0 | Fondations | Monorepo, `BobineKit` extrait de PocketPrint (protocole, BLE, file lente, tramage), tests des octets du protocole | PocketPrint Mac fonctionne en s'appuyant sur `BobineKit` |
| M1 | Données | Projet Supabase, migrations, RLS, RPC `join_party` / `claim_name` / `submit`, bucket photos, jeu d'essai | Tests SQL : un invité ne peut ni lire les autres envois, ni voler un nom, ni spammer |
| M2 | Site invités | 4 écrans, envoi texte + photo, déploiement Pages | Un envoi depuis un téléphone en 4G arrive dans la base |
| M3 | App iPhone — cœur | Connexion imprimante, création de soirée, ticket QR, temps réel, file, impression texte simple en bandeau continu | Une soirée de test complète : QR → envoi → ticket imprimé |
| M4 | Rendus | Polices, tailles, marques, 4 mises en page photo, trame, séparateurs, image de la bande, effacement | Les rendus correspondent aux maquettes |
| M5 | Répétition générale | 10–20 téléphones, rouleaux de rechange, batterie, mauvaise 4G, reconnexions | Une heure de soirée simulée sans intervention |

## 7. Questions ouvertes
- Adresse du site : `flodevbob.github.io/labobine` ou un nom de domaine ?
- Compte Supabase à créer (gratuit) ; région UE.
- Mode gris de l'imprimante (nom de modèle se terminant par `_GY` ?) : pas nécessaire pour la V1.
- Durée de conservation : tout effacer à la fin, ou garder 7 jours pour récupérer la bande ?
- Modération : validation désactivée par défaut, filtre de mots en option plus tard.
