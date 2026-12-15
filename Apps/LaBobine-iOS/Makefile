# LaBobine — commandes de développement
# Prérequis : Xcode, XcodeGen (brew install xcodegen)

PROJECT := LaBobine.xcodeproj
export DEVELOPER_DIR ?= /Applications/Xcode.app/Contents/Developer

.PHONY: help setup project open build clean

help: ## Affiche cette aide
	@grep -E '^[a-z]+:.*## ' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  make %-8s %s\n", $$1, $$2}'

setup: ## Vérifie les outils et crée Config/Local.xcconfig
	@command -v xcodegen >/dev/null || { echo "XcodeGen manquant : brew install xcodegen"; exit 1; }
	@test -f Config/Local.xcconfig || cp Config/Local.xcconfig.example Config/Local.xcconfig

project: setup ## Génère LaBobine.xcodeproj depuis project.yml
	xcodegen generate

open: project ## Génère puis ouvre le projet dans Xcode
	open $(PROJECT)

build: project ## Compile l'app (Debug)
	xcodebuild -project $(PROJECT) -scheme LaBobine -configuration Debug -destination "generic/platform=iOS Simulator" build

clean: ## Supprime les fichiers générés
	rm -rf $(PROJECT) build DerivedData
