# Imprimante Crafts&Co (`CRAFTS&CO_4777`) : protocole

Testé le 12 décembre 2026 avec l'app Mac PocketPrint (`~/Documents/PocketPrint`).

## Matériel
- Modèle annoncé : `D1_LJ20C_KS`, firmware V3.1.10. Le nom 4777 couvre plusieurs générations : se fier au modèle.
- Famille LuckPrinter / Lujiang (app d'origine : Luck Jingle ; app Crafts&Co : Fichero Printer).
- Tête de 384 points, 203 dpi (48 mm imprimables).
- Bluetooth Low Energy. Ne pas appairer dans les réglages Bluetooth du système.

## Canal BLE
Services équivalents, par ordre de préférence :
- `18F0` : écriture `2AF1`, notifications `2AF0`
- `FF00` : écriture `FF02`, notifications `FF01`

## Impression
1. (option) densité `10 FF 10 00 nn` (0 légère, 1 moyenne, 2 foncée), puis 100 ms
2. réveil : 12 × `00`, puis 50 ms
3. activer : `10 FF F1 03`, puis 50 ms
4. image : `1D 76 30 00 wL wH hL hH` + données 1 bit (bit de poids fort à gauche, 1 = noir), largeur 48 octets.
   Pas de forme compressée (`1F 10`) : essayée le 30 décembre 2026, l'imprimante reçoit tout, n'imprime rien et ne répond rien.
5. marque « dernière page » `1B BB BB` (sauf en bandeau continu)
6. 500 ms
7. (option) avance `1B 4A n` (8 points ≈ 1 mm), puis 300 ms — à omettre en bandeau continu
8. arrêt : `10 FF F1 45`

Réponses (relevées le 30 décembre 2026) : un premier « OK » suit le réglage de densité ; celui de fin d'impression (ou `0xAA`)
arrive environ 0,3 s après le dernier octet de l'image, avant la commande d'arrêt. Seul un « OK » reçu après la fin de l'image compte.

Avec la mauvaise paire activer/arrêter (celle d'AiYin : `10 FF FE 01` / `10 FF FE 45`), l'imprimante accepte les données sans rien imprimer.

## Infos
| Commande | Octets | Réponse |
|---|---|---|
| Modèle | `10 FF 20 F0` | texte |
| Firmware | `10 FF 20 F1` | texte |
| N° de série | `10 FF 20 F2` | texte |
| Batterie | `10 FF 50 F1` | dernier octet = % |
| État | `10 FF 40` | 1 octet : 0x01 impression, 0x02 capot, 0x04 papier, 0x08 batterie faible, 0x10/0x40 surchauffe, 0x20 en charge |
| Veille | `10 FF 13` | 2 octets, minutes (gros-boutiste) |
| Régler la veille | `10 FF 12 HH LL` | — |

## Débit : le point critique
L'imprimante a une petite mémoire : envoyée trop vite, elle imprime une bande puis coupe la liaison.
- Lente (sûre) : 20 octets / 50 ms ≈ 400 o/s (valeurs de TiMini-Print)
- Normale : 60 octets / 30 ms ≈ 2 ko/s (fonctionne pour des photos en hauteur)
- Rapide : 180 octets / 15 ms : déconseillé

- **Automatique (réglage par défaut)** : l'imprimante donne le rythme sur `FF03` (`01 n` : n paquets de plus, `02 LL HH` : taille maximale), par le canal `FF00`. À défaut, 100 octets / 40 ms.
- `FF 10` + 4 octets sur `FF01` : mémoire saturée, une partie de l'image est perdue.

Trop lent abîme aussi l'impression : le noir pâlit et se strie, sans doute parce que la tête refroidit en attendant les données.
Réglages retenus : rythme de l'imprimante, densité 2 (celle de l'app officielle, échelle 0 à 2).
Journaux des apps Mac : `~/Library/Logs/LaBobine/<app>.log`.

Déconnexions à vide : probablement la mise en veille ; une question toutes les 30 s (batterie) maintient la liaison, et la reconnexion automatique rattrape le reste.

## Paramètres connus et leur statut (analyse du 30 décembre 2026)
| Paramètre | Octets | Statut |
|---|---|---|
| Noir | `10 FF 10 00 n` (0–2), lecture `10 FF 11` | utilisé : 2. Vérifié : relu 0, 1, 2 après réglage, et 2 est le plus noir |
| Type de papier | `10 FF 84 n` (2 = rouleau) | essayé : accepté, aucune différence visible ; non utilisé |
| Vitesse | `10 FF C0 n` | valeurs inconnues ; jamais envoyée par l'app du fabricant pour cette famille |
| Chauffe | `1F 70 01 n` | autres modèles seulement ; non essayé (valeurs inconnues, risque de surchauffe) |
| Mode d'image | 4e octet de `1D 76 30` | 1 à 3 doublent les points : moins fin |

Incidents sur `FF01` (SDK du fabricant, pas encore observés ici) : `FF 01` plus de papier, `FF 02` capot ouvert,
`FF 03` / `FF 13` surchauffe, `FF 04` batterie faible. Les trois premiers rendent le ticket « à refaire ».

L'écran Imprimante de l'app iPhone imprime un ticket d'essai et une comparaison des réglages, et partage le journal.

### Ce que la tête sait tracer (papier, noir 2, 30 décembre 2026)
- Trait vertical de 1 point : presque invisible ; 2 points : en pointillé ; 3 à 4 points : correct.
- Après du blanc, les 2 à 3 premières lignes ne marquent pas (tête froide) : bords hauts effrangés, traits horizontaux amincis.
- Une ligne horizontale de 4 points sur toute la largeur sort très pâle au milieu.
- Tramage : les gris clairs (points isolés) disparaissent.
- L'app officielle montre les mêmes limites (bord haut effrangé, détails fins pâles) : la différence vient surtout de ses dessins aux traits épais.
- L'iPhone suit bien le rythme de l'imprimante (3 000 à 3 900 o/s) et reçoit le « OK » de fin.

## Références
- github.com/0xMH/fichero-printer (docs/PROTOCOL.md)
- github.com/Dejniel/TiMini-Print (famille « luck »)
- github.com/Finkelrf/fichero-pinter-ha (testé sur le même modèle, `D1_LJ20C_KS`, firmware V3.1.10)
- github.com/MarvinQuevedo/s1print (docs/LUCKPRINTER_SDK.md : crédits FF03, séquence de l'app du fabricant)
- github.com/marffinn/FicheroStudio-Mini-Thermal-Printer (4777 d'une autre génération, firmware V1.08, image compressée)
- github.com/gueritta/fichero-protocol-re (PROTOCOL-4777.md, PROTOCOL-TRANSPORT.md)
