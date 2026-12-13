# Imprimante Crafts&Co (`CRAFTS&CO_4777`) : protocole

Testé le 12 décembre 2026 avec l'app Mac PocketPrint (`~/Documents/PocketPrint`).

## Matériel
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
4. image : `1D 76 30 00 wL wH hL hH` + données 1 bit (bit de poids fort à gauche, 1 = noir), largeur 48 octets
5. marque « dernière page » `1B BB BB` (sauf en bandeau continu)
6. 500 ms
7. (option) avance `1B 4A n` (8 points ≈ 1 mm), puis 300 ms — à omettre en bandeau continu
8. arrêt : `10 FF F1 45` → réponse « OK » ou `0xAA`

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

Déconnexions à vide : probablement la mise en veille ; une question toutes les 30 s (batterie) maintient la liaison, et la reconnexion automatique rattrape le reste.

## Références
- github.com/0xMH/fichero-printer (docs/PROTOCOL.md)
- github.com/Dejniel/TiMini-Print (famille « luck »)
