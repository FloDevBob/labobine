# La Bobine — consignes pour Claude

Lire d'abord `docs/PLAN.md`, puis `docs/DESIGN.md` et `docs/PROTOCOLE.md`.
Maquettes : copie locale du canevas Claude Design dans `docs/maquettes/` (une page HTML par écran, `canvas.json` donne les titres).

## Contexte
- Propriétaire : Florian (FloDevBob), designer UX/UI, développe aussi Lalabob (`~/Documents/Lalabob`) : reprendre ses conventions.
- Interface et documentation en **français**.
- Pas de compte Apple Developer payant : signature locale (Mac) / équipe personnelle gratuite (iPhone, 7 jours).

## Conventions Swift
- Swift 6, concurrence stricte, `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, SwiftUI + Observation.
- Projets Xcode générés par **XcodeGen** (`project.yml`, `make project`, `make open`) ; ne jamais éditer le `.xcodeproj`.
- Cibles : iOS 26 et macOS 26 minimum.
- Code partagé dans `Packages/BobineKit` ; tests avec `make test` (octets du protocole, rendus de référence).
  `xcode-select` pointe sur les Command Line Tools : le Makefile force `DEVELOPER_DIR` sur Xcode (sinon pas de module Testing).
- `BobineModel` et `BobineRender` sont non isolés (fonctions pures, rendu possible hors du fil principal) ; `BobinePrinter` est en `MainActor` par défaut.
- Le rendu n'utilise que CoreGraphics / CoreText (pas d'AppKit ni d'UIKit) pour rester identique sur iOS et macOS.
- CoreBluetooth : `@preconcurrency import CoreBluetooth`, délégués sur la file principale.

## Web
- `web/` : Vite + TypeScript, sans framework, `@supabase/supabase-js`. Aucun secret dans le dépôt (la clé « anon » Supabase est publique par nature ; la clé `service_role` ne doit jamais apparaître).
- `make web` : site en local sur Supabase local (`web/.env.local`, non versionné). Écrans dans `web/src/screens/`, un fichier par écran ; DOM construit avec `h()` (`web/src/dom.ts`).
- Polices hébergées avec le site (paquets Fontsource), pas de Google Fonts.
- La trame « Points » de l'aperçu (`web/src/halftone.ts`) suit la règle de docs/PLAN.md § 5 ; `BobineRender/Halftone.swift` fait le même calcul : modifier les deux ensemble.
- Les index des marques (`style.marks`) comptent les mots séparés par des espaces (`text.split(/\s+/)`), comme le fera l'iPhone.
- Icône d'écran d'accueil (iOS, Dock du Mac, Android) : variante « contribution » de l'icône admin de l'app iPhone (même dessin, autre fond). Source `web/icons/contribution-1024.png`, `make web-icons` (couleur du fond dans `FOND` si elle change) ; le manifest n'a pas de `start_url` pour garder le `?e=CODE` de la page ajoutée.
- Déploiement : `.github/workflows/site.yml` (variables de dépôt `SUPABASE_URL`, `SUPABASE_ANON_KEY`).

## App iPhone
- `Apps/LaBobine-iOS` (`make ios`) : SwiftUI, SDK `supabase-swift`. Adresse du projet et clé publishable dans `Config/Base.xcconfig` et `Config/Supabase.xcconfig` (publiques) ; équipe de signature dans `Config/Local.xcconfig` (non versionné).
- Couleurs (mode clair et sombre) : encre `Palette.ink` seulement sur une couleur vive ; sur fond système, `.primary` / `.secondary` ; vert de mise en avant `Palette.accent` (adaptatif, aussi teinte globale de l'app).
- `LiveParty` : temps réel + relecture toutes les 15 s, impression un envoi à la fois avec `PrinterBLE.print(_:settings: .ribbon)` (attend la fin) ; un envoi n'est marqué `printed` qu'une fois sorti, sinon il repasse `queued`.
- Rendu (`TicketRender`) : reprend le CSS du site, agrandi au rapport des largeurs (texte 364/264, photo 364/270, QR 364/200) pour couper les lignes comme l'aperçu ; lignes équilibrées (`LaidText`, comme `text-wrap: balance`).
- Polices (Manuscrit = Caveat, Sans = Bricolage, Machine = Courier Prime ; « serif » des anciens envois → Machine) : les WOFF2 du site (`web/node_modules/@fontsource*`) copiés dans `BobineRender/Resources/Fonts`, avec leurs licences (OFL ou Apache 2.0). Changer une police du site = recopier le fichier.
- Composition en deux passes (`Scene`) : seules les photos sont tramées (Floyd–Steinberg), texte, traits, trame Points et QR sont seuillés.
- Photos jamais recadrées : toute la largeur utile, hauteur selon leur format (site : le cadre s'anime à la nouvelle hauteur). Mises en page : full, comic, points, wanted (« polaroid » n'est plus proposé, imprimé comme full).
- Stickers : un SVG par dessin dans `web/src/stickers/` (source unique), liste des ids aussi dans `private.sticker_ids()` ; `make stickers` en tire les PNG de `BobineRender/Resources/Stickers`. Imprimés sur deux tiers de la bande, centrés, couleurs tramées.
- Pseudos : collections dans `Lists.swift` (`NameCollection` : Noël, Toute l'année, chacune avec sa part « un brin transgressive »). L'invité en choisit un ou invente le sien (`claim_custom_name`, 2 à 30 caractères). Un pseudo ne sert qu'une fois par soirée, sans tenir compte des accents, majuscules ni ponctuation : même règle dans `private.name_key` (SQL), `nameKey` (`screens/name.ts`) et `NameKey` (Swift), à modifier ensemble.
- File d'attente : toucher un envoi ouvre l'aperçu du ticket ; « Imprimer maintenant » (`LiveParty.printNow`) passe devant, même en pause.
- Site : Écrire / Photo / Sticker sont trois panneaux d'un même écran (`screens/compose.ts`) qui glissent ; sur tous les écrans, le bouton d'action reste visible en bas (`actionBar` et classe `has-bar`), seul le contenu défile.
- Chaque ticket imprimé est gardé en PNG sur l'iPhone (`StripStore`, Application Support/Bandes/<soirée>) pour l'image de la bande ; « Terminer et effacer » supprime photos puis envois en ligne et ferme la soirée.

## Supabase
- Migrations SQL dans `supabase/migrations`, RLS activée sur toutes les tables, accès invités uniquement via les fonctions RPC décrites dans le plan.
- En local : Colima (Docker) + CLI Supabase, `make db-start`, `make db-reset`, `make db-test` (pgTAP, `supabase/tests`). Configuration dans `supabase/config.jsonc` (pile Docker classique).
- Les RPC lèvent des codes d'erreur stables (`party_not_found`, `name_taken`, `too_soon`…, liste en tête de `20261213000100_guest_rpc.sql`) que le site traduit en français.
- Les fonctions utilisées par les politiques RLS vivent dans le schéma `private` (non exposé par l'API).

## Règles du projet
- Imprimer en vitesse `.auto` (rythme de l'imprimante), image brute, densité 2. Ne jamais imposer un rythme fixe plus rapide que « Normale » sans test.
- Bandeau continu : pas d'avance papier ni de marque de fin entre deux envois ; blancs du haut et du bas rognés au rendu (`Bitmap.tightened`, dans `Scene.render`), séparateur « ciseaux » par défaut.
- Texte imprimé : toujours gras et jamais petit (l'imprimante perd les traits fins). Petites lignes en `TicketRender.typed` (style « courrier » : Courier Prime gras, pseudos, heure, légendes) ou `label` (Bricolage 800), jamais sous `minSize` ; Special Elite réservée au gros titre « Recherché·e » et aux étoiles. Tailles à garder en phase avec `web/src/style.css`.
- Limites mesurées sur papier : traits d'au moins 3 points (5 à 6 pour une ligne horizontale) ; la tête chauffe avec 2 à 3 lignes de retard, compensé par `Scene.preheated` (texte et traits, ni photos ni QR).
- Contrastes AA : texte encre sur les couleurs vives.
