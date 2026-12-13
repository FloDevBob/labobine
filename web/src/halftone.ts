// Trame « Points » (docs/PLAN.md § 5, version validée sur le canevas) :
// points ronds sur une grille inclinée à 45°, espacement 6 points d'impression,
// rayon = 6 × 0,71 × √(sombre), image éclaircie avant (gamma 0,7).
// Calculée à 384 points de large, la largeur de la tête : l'aperçu montre la vraie densité.
// L'iPhone refait le même calcul pour l'impression (BobineRender) ; garder les deux en phase.

export const HEAD_WIDTH = 384
const SPACING = 6
const RADIUS_FACTOR = 0.71
const GAMMA = 0.7

/** Dessine la trame de `source` (niveaux de gris) dans un nouveau canevas de 384 de large. */
export function halftone(source: CanvasImageSource & { width: number; height: number }): HTMLCanvasElement {
  const width = HEAD_WIDTH
  const height = Math.max(1, Math.round((source.height * width) / source.width))

  // Niveaux de gris à la taille de la tête.
  const sample = document.createElement('canvas')
  sample.width = width
  sample.height = height
  const sctx = sample.getContext('2d', { willReadFrequently: true })!
  sctx.fillStyle = '#fff'
  sctx.fillRect(0, 0, width, height)
  sctx.drawImage(source, 0, 0, width, height)
  const px = sctx.getImageData(0, 0, width, height).data
  const lum = (x: number, y: number) => {
    const xi = Math.min(width - 1, Math.max(0, Math.round(x)))
    const yi = Math.min(height - 1, Math.max(0, Math.round(y)))
    const i = (yi * width + xi) * 4
    return (0.299 * px[i]! + 0.587 * px[i + 1]! + 0.114 * px[i + 2]!) / 255
  }

  const out = document.createElement('canvas')
  out.width = width
  out.height = height
  const ctx = out.getContext('2d')!
  ctx.fillStyle = '#fff'
  ctx.fillRect(0, 0, width, height)
  ctx.fillStyle = '#000'

  // Grille tournée de 45° : on parcourt (u, v) dans le repère tourné, assez large pour couvrir l'image.
  const cos = Math.SQRT1_2
  const sin = Math.SQRT1_2
  const reach = Math.ceil((width + height) / SPACING) + 2
  for (let i = -reach; i <= reach; i++) {
    for (let j = -reach; j <= reach; j++) {
      const u = i * SPACING
      const v = j * SPACING
      const x = u * cos - v * sin + width / 2
      const y = u * sin + v * cos + height / 2
      if (x < -SPACING || y < -SPACING || x > width + SPACING || y > height + SPACING) continue
      // Moyenne sur une petite croix autour du centre, puis éclaircissement (gamma 0,7).
      const b = (lum(x, y) * 2 + lum(x - 2, y) + lum(x + 2, y) + lum(x, y - 2) + lum(x, y + 2)) / 6
      const dark = 1 - Math.pow(b, GAMMA)
      const r = SPACING * RADIUS_FACTOR * Math.sqrt(dark)
      if (r < 0.35) continue
      ctx.beginPath()
      ctx.arc(x, y, r, 0, Math.PI * 2)
      ctx.fill()
    }
  }
  return out
}
