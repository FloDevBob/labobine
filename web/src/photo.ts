// Préparation des photos avant envoi (docs/PLAN.md § 1) : 768 px de large, niveaux de gris, JPEG ~80 %.
// Rapide même en 4G faible, et sous la limite de 1,5 Mo du bucket.

const WIDTH = 768
const MAX_HEIGHT = 1536 // une photo très haute ne doit pas dérouler un mètre de papier
const MAX_BYTES = 1_500_000

export async function preparePhoto(file: File): Promise<Blob> {
  // L'orientation EXIF est appliquée par défaut (imageOrientation: 'from-image').
  const bitmap = await createImageBitmap(file)
  const scale = Math.min(1, WIDTH / bitmap.width, MAX_HEIGHT / bitmap.height)
  const width = Math.round(bitmap.width * scale)
  const height = Math.round(bitmap.height * scale)

  const canvas = document.createElement('canvas')
  canvas.width = width
  canvas.height = height
  const ctx = canvas.getContext('2d')
  if (!ctx) throw new Error('canvas')
  ctx.fillStyle = '#fff'
  ctx.fillRect(0, 0, width, height)
  ctx.drawImage(bitmap, 0, 0, width, height)
  bitmap.close()

  // Niveaux de gris (luminance Rec. 601) : à la main, `ctx.filter` n'existe pas dans Safari.
  const image = ctx.getImageData(0, 0, width, height)
  const px = image.data
  for (let i = 0; i < px.length; i += 4) {
    const y = 0.299 * px[i]! + 0.587 * px[i + 1]! + 0.114 * px[i + 2]!
    px[i] = px[i + 1] = px[i + 2] = y
  }
  ctx.putImageData(image, 0, 0)

  for (const quality of [0.8, 0.7, 0.55]) {
    const blob = await new Promise<Blob | null>((resolve) => canvas.toBlob(resolve, 'image/jpeg', quality))
    if (blob && blob.size <= MAX_BYTES) return blob
  }
  throw new Error('photo_too_big')
}
