# La Bobine : choix de design

Référence visuelle : canevas Claude Design « La Bobine — maquettes ».

## Univers
- **Site invités** : collage / scrapbooking. Fond à petits carreaux gris-bleu, tickets thermiques blancs à bord cranté, bouts de scotch colorés, annotations au marqueur, ombres franches noires (style néo-brutaliste léger).
- **App iPhone** : sobre, dans l'air du temps iOS 26 (grandes listes groupées, boutons ronds « verre », barre d'onglets flottante), avec la palette en petites touches.
- **Ce qui est imprimé** reste noir et blanc (papier thermique), scotch dessiné compris.

## Palette

| Nom | Hex | Rôle | Contraste |
|---|---|---|---|
| Encre | `#1E1F24` | Texte, contours, ombres franches | — |
| Papier | `#FFFFFF` | Tickets, cartes, champs | encre 16:1 |
| Quadrillé | `#E7EBF1` (lignes `#CDD4DF`, pas 20 px) | Fond du site | encre 15:1 |
| Corail | `#FF5B3A` | **Couleur principale du site** (bouton « Hop, dans la bobine ! »), corps de l'imprimante animée | encre 5,3:1 |
| Menthe | `#7DE8C1` | **Couleur principale de l'app**, messages prêts, voyants | encre 11:1 |
| Menthe foncé | `#0B7350` | Liens, icônes et texte coloré dans l'app | sur blanc 5,9:1, sur `#F2F2F7` 5,3:1 |
| Citron | `#D4F24A` | Sélection, rouleau du logo, scotch | encre 13:1 |
| Lilas | `#A38BFF` | Onglet actif du site, pastilles | encre 6:1 |
| Rose | `#FF8AD4` | Scotch, confettis | encre 7,7:1 |

**Règle** : sur une couleur vive, le texte est toujours encre, jamais blanc (blanc sur corail 3,1:1, sur menthe 1,5:1). Les couleurs vives ne servent pas de couleur de texte sur fond clair ; utiliser l'encre ou le menthe foncé.

Destructif dans l'app (« Retirer », « Effacer la soirée ») : rouge système iOS.

## Typographie
- Interface du site : **Bricolage Grotesque** (500/700/800).
- Interface de l'app : police système (SF Pro).
- Styles d'impression proposés aux invités : **Manuscrit** = Caveat 700, **Sans** = Bricolage Grotesque 800 en capitales, **Serif** = DM Serif Display. Tailles M / L / XL (M agrandi pour l'impression le 30 décembre 2026 : Manuscrit 30, Sans 21, Machine 22 px ; maquette : Manuscrit 26/34/46, Sans 19/25/34, Serif 22/29/40 px dans la maquette).
- Annotations : Permanent Marker. Nom, heure et légendes Points / Recherché·e : Courier Prime 700 (Special Elite, trop fine, était illisible à l'impression). BD : Bangers.

## Logo
Rouleau de ticket vu de face (rouleau citron, tranche avec cercle corail et trou noir), bande de papier à moitié déroulée qui pend, bord inférieur cranté. Version noir et blanc sur le ticket QR.

## Libellés
- Choisir son pseudo : « J'assume ce pseudo »
- Envoyer : « Hop, dans la bobine ! » (icône : demi-ticket cranté)
- Après envoi : titre « Ça déroule ! », bouton « Encore un ticket ! »
- Carte d'accueil : « C'est quoi, La Bobine ? — Une petite imprimante tourne dans la soirée : tes mots et tes photos sortent sur un long ruban de papier. À la fin, on déroule tout et on relit la soirée ! »

## Mises en page des photos
1. **Polaroid** : cadre blanc incliné, scotch noir en haut, flèche dessinée qui chevauche le bas de la photo (liseré blanc), légende au marqueur juste dessous.
2. **Pleine** : toute la largeur, grands coins arrondis, légende en gras dessous.
3. **BD** : cadre noir épais, image très contrastée, encart « PENDANT CE TEMPS… », légende Bangers dans un cadre.
4. **Points** : trame de points ronds inclinée à 45°, espacement 6 points d'impression (≈ 0,75 mm), rayon proportionnel à √(sombre), image éclaircie (gamma 0,7). Version validée.

## Texte
Toucher un mot dans l'aperçu : 1er toucher = entouré (ellipse irrégulière), 2e = souligné (trait ondulé), 3e = rien.

## Animation « Ça déroule ! » (jouée une seule fois)
1. L'imprimante corail vibre ; le ticket sort de la fente par à-coups (20 pas), le texte apparaît depuis le haut.
2. Le ticket se balance, base encore dans la fente.
3. Arrachage : une copie opaque passe au premier plan et s'envole en tournoyant ; confettis aux couleurs de la palette.
Respecter `prefers-reduced-motion`.

## Accessibilité
- Contrastes AA (voir palette), cibles tactiles ≥ 44 px, vrais `<button>` / `<input>` avec libellés.
- Placeholders `#646C7A` (5,3:1 sur blanc).
