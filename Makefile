# La Bobine — commandes de développement
# Prérequis : Xcode, XcodeGen (brew install xcodegen)
# Utilise la chaîne d'outils de Xcode même si xcode-select pointe sur les Command Line Tools
# (sans Xcode, `swift test` ne trouve pas le module Testing).

export DEVELOPER_DIR ?= /Applications/Xcode.app/Contents/Developer
KIT := Packages/BobineKit

.PHONY: stickers web-icons help test ios pocketprint db-start db-stop db-reset db-test web web-build clean

help: ## Affiche cette aide
	@grep -E '^[a-z]+:.*## ' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  make %-12s %s\n", $$1, $$2}'

test: ## Tests de BobineKit (octets du protocole, modèle, rendus)
	cd $(KIT) && swift test

ios: ## Génère et ouvre l'app iPhone La Bobine dans Xcode
	$(MAKE) -C Apps/LaBobine-iOS open

pocketprint: ## Génère et ouvre l'outil Mac PocketPrint
	$(MAKE) -C Apps/PocketPrint-macOS open

db-start: ## Démarre Colima puis Supabase en local (studio : http://127.0.0.1:54323)
	@colima status >/dev/null 2>&1 || colima start --cpu 4 --memory 6
	supabase start

db-stop: ## Arrête Supabase (les données locales sont gardées)
	supabase stop

db-reset: ## Rejoue les migrations et le jeu d'essai (NOEL-26)
	supabase db reset

db-test: ## Tests de sécurité SQL (pgTAP)
	supabase test db

web: ## Site invités en local (http://localhost:5173/?e=NOEL-26), Supabase local démarré
	@test -f web/.env.local || { echo "Créer web/.env.local depuis web/.env.example (clé : supabase status)"; exit 1; }
	cd web && npm install --no-fund --no-audit && npm run dev

web-icons: ## Tire les icônes d'écran d'accueil du site de web/icons/contribution-1024.png
	scripts/web-icons.sh

web-build: ## Vérifie les types et construit le site (web/dist)
	cd web && npm run build

clean: ## Supprime les fichiers générés
	rm -rf $(KIT)/.build
	$(MAKE) -C Apps/PocketPrint-macOS clean

stickers: ## Convertit les stickers SVG du site en PNG pour l’impression
	scripts/stickers.sh
