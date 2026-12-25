#!/bin/sh
# Stickers : les dessins du site (web/src/stickers/*.svg) deviennent des PNG pour l'impression (BobineRender).
# Rendu par Quick Look (moteur de Safari), 256 px de côté ; l'iPhone les imprime à cette taille (256 points) et les trame.
set -e
cd "$(dirname "$0")/.."
OUT=Packages/BobineKit/Sources/BobineRender/Resources/Stickers
TMP=$(mktemp -d)
for svg in web/src/stickers/*.svg; do
  name=$(basename "$svg" .svg)
  qlmanage -t -s 256 -o "$TMP" "$svg" >/dev/null 2>&1
  sips -s format png "$TMP/$name.svg.png" --out "$OUT/$name.png" >/dev/null
done
rm -rf "$TMP"
echo "$(ls $OUT | wc -l | tr -d ' ') stickers dans $OUT"
