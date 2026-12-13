# PocketPrint

App macOS pour imprimer depuis le Mac sur l'imprimante thermique de poche Crafts&Co
(famille « LuckPrinter » : Luck Jingle / Fichero). Outil de diagnostic de La Bobine : le protocole, le Bluetooth et le rendu viennent de `Packages/BobineKit`.

## Lancer

    make open      # génère le projet (XcodeGen) et l'ouvre dans Xcode

Puis ⌘R. Signature locale, aucun compte Apple nécessaire. Au premier lancement, macOS demande l'accès au Bluetooth.

## Tester l'imprimante

1. Allumer l'imprimante (sans l'appairer dans les réglages Bluetooth du Mac), cliquer « Rechercher », puis « Connecter ».
2. « Modèle », « Batterie » : la réponse s'affiche dans le journal.
3. Imprimer la page de test (protocole Lujiang, 384 points). Rien ne sort ? Essayer le protocole AiYin.
4. « Copier » le journal pour le partager.

Protocole : github.com/0xMH/fichero-printer (docs/PROTOCOL.md).
