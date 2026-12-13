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
- La trame « Points » de l'aperçu (`web/src/halftone.ts`) suit la règle de docs/PLAN.md § 5 ; `BobineRender` devra produire la même.
- Les index des marques (`style.marks`) comptent les mots séparés par des espaces (`text.split(/\s+/)`), comme le fera l'iPhone.
- Déploiement : `.github/workflows/site.yml` (variables de dépôt `SUPABASE_URL`, `SUPABASE_ANON_KEY`).

## Supabase
- Migrations SQL dans `supabase/migrations`, RLS activée sur toutes les tables, accès invités uniquement via les fonctions RPC décrites dans le plan.
- En local : Colima (Docker) + CLI Supabase, `make db-start`, `make db-reset`, `make db-test` (pgTAP, `supabase/tests`). Configuration dans `supabase/config.jsonc` (pile Docker classique).
- Les RPC lèvent des codes d'erreur stables (`party_not_found`, `name_taken`, `too_soon`…, liste en tête de `20261213000100_guest_rpc.sql`) que le site traduit en français.
- Les fonctions utilisées par les politiques RLS vivent dans le schéma `private` (non exposé par l'API).

## Règles du projet
- Ne jamais envoyer à l'imprimante plus vite que le réglage « Normale » sans test.
- Bandeau continu : pas d'avance papier ni de marque de fin entre deux envois.
- Contrastes AA : texte encre sur les couleurs vives.
