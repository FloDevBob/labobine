// Stickers : un fichier SVG par dessin (src/stickers/), dans l'esprit du logo (trait encre, aplats de la palette).
// La liste est la même dans la base (private.sticker_ids) ; l'iPhone imprime les PNG tirés de ces SVG
// (scripts/stickers.sh). Ajouter un sticker = un SVG ici, son id dans la base, puis `make stickers`.

const files = import.meta.glob<string>('./stickers/*.svg', { query: '?raw', import: 'default', eager: true })

export interface Sticker {
  id: string
  label: string
  svg: string
}

const groups: { title: string; items: [string, string][] }[] = [
  {
    title: 'La mascotte',
    items: [['hourra', 'Hourra !'], ['mdr', 'Mdr'], ['love', 'Amoureuse'], ['wink', 'Clin d’œil'], ['dance', 'Ça danse'], ['dodo', 'KO']],
  },
  {
    title: 'La fête',
    items: [['popper', 'Cotillon'], ['cheers', 'Tchin !'], ['disco', 'Boule disco'], ['dinde', 'Dinde de Noël'],
      ['hat', 'Chapeau pointu'], ['vinyl', 'Vinyle']],
  },
  {
    title: 'Second degré',
    items: [['saucisse', 'Ça va saucisse ?'], ['cornichon', 'Cornichon cool'], ['raclette', 'Raclette'],
      ['flamant', 'Bouée flamant rose'], ['dalida', 'Tatouage Dalida'], ['moustache', 'Moustache']],
  },
]

/** SVG prêt à insérer : décoratif, le nom est porté par le bouton qui le contient. */
function svgFor(id: string): string {
  const raw = files[`./stickers/${id}.svg`] ?? ''
  return raw.replace('<svg ', '<svg class="sticker-art" aria-hidden="true" focusable="false" ')
}

export const stickerGroups = groups.map((group) => ({
  title: group.title,
  items: group.items.map(([id, label]): Sticker => ({ id, label, svg: svgFor(id) })),
}))

export const stickers: Sticker[] = stickerGroups.flatMap((group) => group.items)

export function stickerById(id: string): Sticker | undefined {
  return stickers.find((sticker) => sticker.id === id)
}
