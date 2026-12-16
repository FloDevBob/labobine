#!/bin/sh
# Icônes du site invités (« contribution ») pour l'écran d'accueil iOS, le Dock du Mac et Android.
# Source : web/icons/contribution-1024.png, carré, sans coins arrondis (iOS et macOS arrondissent eux-mêmes).
# Variante de l'icône admin (app iPhone) : même dessin, autre fond. FOND = couleur de ce fond, sans « # »,
# pour la marge de la version « maskable » (Android découpe un cercle de 80 % du côté).
set -e
cd "$(dirname "$0")/.."
SRC=web/icons/contribution-1024.png
FOND=${FOND:-A38BFF}
OUT=web/public
TMP=$(mktemp -d)

# Opaque : un passage par JPEG retire la couche alpha (iOS mettrait du noir sous la transparence).
sips -s format jpeg -s formatOptions best "$SRC" --out "$TMP/opaque.jpg" >/dev/null
png() { sips -s format png -z "$1" "$1" "$TMP/opaque.jpg" --out "$2" >/dev/null; }

png 180 "$OUT/apple-touch-icon.png"
png 192 "$OUT/icon-192.png"
png 512 "$OUT/icon-512.png"
# Maskable : le dessin réduit à 80 %, entouré du fond.
png 410 "$TMP/maskable.png"
sips --padToHeightWidth 512 512 --padColor "$FOND" "$TMP/maskable.png" --out "$OUT/icon-512-maskable.png" >/dev/null 2>&1

rm -rf "$TMP"
echo "Icônes du site dans $OUT"
